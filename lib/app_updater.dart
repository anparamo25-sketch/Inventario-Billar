import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppUpdateInfo {
  final String version;
  final int build;
  final String downloadUrl;
  final String assetName;

  const AppUpdateInfo({
    required this.version,
    required this.build,
    required this.downloadUrl,
    required this.assetName,
  });
}

class AppUpdater {
  // Mismo patrón de Billares Don Miguel: manifiesto remoto independiente
  // del código de la aplicación y del archivo pubspec.yaml.
  static const String updateManifestUrl =
      'https://raw.githubusercontent.com/anparamo25-sketch/Inventario-Billar/main/update.json';

  static Future<String> _getText(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final uri = Uri.parse(url).replace(
        queryParameters: {
          ...Uri.parse(url).queryParameters,
          't': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
      final request = await client.getUrl(uri).timeout(
        const Duration(seconds: 15),
      );
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.cacheControlHeader, 'no-cache')
        ..set(HttpHeaders.pragmaHeader, 'no-cache')
        ..set(HttpHeaders.userAgentHeader, 'Inventario-Billar-Updater/2.0');

      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'HTTP ${response.statusCode} al consultar update.json',
          uri: uri,
        );
      }
      return await response.transform(utf8.decoder).join();
    } on TimeoutException {
      throw Exception('La consulta de actualización agotó el tiempo de espera.');
    } on SocketException catch (e) {
      throw Exception('Sin conexión a Internet: ${e.message}');
    } on HttpException catch (e) {
      throw Exception(e.message);
    } on HandshakeException {
      throw Exception('No se pudo establecer una conexión segura con GitHub.');
    } finally {
      client.close(force: true);
    }
  }

  static Future<AppUpdateInfo> check() async {
    final raw = await _getText(updateManifestUrl);
    final Map<String, dynamic> manifest;
    try {
      manifest = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on FormatException {
      throw Exception('El archivo update.json no contiene JSON válido.');
    } on TypeError {
      throw Exception('El formato de update.json no es válido.');
    }

    // Compatible con el manifiesto usado en Billares Don Miguel.
    final published = (manifest['version'] ?? '').toString().trim();
    final match = RegExp(r'^(\\d+(?:\\.\\d+)*)\\+(\\d+)$')
        .firstMatch(published);
    if (match == null) {
      throw Exception('update.json debe incluir version con formato x.y.z+build.');
    }

    final version = match.group(1)!;
    final build = int.tryParse(match.group(2)!) ?? 0;
    final downloadUrl =
        (manifest['downloadUrl'] ?? manifest['apk_url'] ?? '').toString().trim();
    final assetName =
        (manifest['assetName'] ?? 'Inventario-Billar-latest.apk').toString();

    final uri = Uri.tryParse(downloadUrl);
    if (build <= 0 ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        !uri.path.endsWith('.apk')) {
      throw Exception('La versión o el enlace APK de update.json no son válidos.');
    }

    return AppUpdateInfo(
      version: version,
      build: build,
      downloadUrl: downloadUrl,
      assetName: assetName,
    );
  }

  static Future<int> currentBuild() async {
    final info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber) ?? 0;
  }

  static Future<void> checkAndShow(BuildContext context) async {
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Buscando actualizaciones...')),
    );

    try {
      final update = await check();
      if (!context.mounted) return;

      final current = await currentBuild();
      if (!context.mounted) return;

      if (update.build <= current) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'La aplicación ya está actualizada. Build actual: $current.',
            ),
          ),
        );
        return;
      }

      final install = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Nueva actualización disponible'),
          content: Text(
            'Versión ${update.version} (build ${update.build}) está disponible.\n\n'
            'La aplicación descargará el APK oficial y abrirá el instalador de Android.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Más tarde'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Actualizar ahora'),
            ),
          ],
        ),
      );

      if (install != true || !context.mounted) return;

      messenger.showSnackBar(
        const SnackBar(content: Text('Descargando actualización...')),
      );

      final directory = await getTemporaryDirectory();
      final safeName = update.assetName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final apkPath = '${directory.path}/$safeName';
      final file = File(apkPath);
      if (await file.exists()) await file.delete();

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      try {
        final request = await client.getUrl(Uri.parse(update.downloadUrl));
        request.headers
          ..set(HttpHeaders.userAgentHeader, 'Inventario-Billar-Updater/2.0')
          ..set(HttpHeaders.cacheControlHeader, 'no-cache');
        final response = await request.close().timeout(
          const Duration(minutes: 3),
        );

        if (response.statusCode != HttpStatus.ok) {
          throw HttpException(
            'HTTP ${response.statusCode} al descargar el APK',
            uri: Uri.parse(update.downloadUrl),
          );
        }

        final sink = file.openWrite();
        await response.pipe(sink);
        if (!await file.exists() || await file.length() < 1024 * 1024) {
          if (await file.exists()) await file.delete();
          throw Exception('El APK descargado está incompleto o no es válido.');
        }
      } finally {
        client.close(force: true);
      }

      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Descarga terminada. Abriendo instalador de Android...'),
        ),
      );

      final result = await OpenFilex.open(
        apkPath,
        type: 'application/vnd.android.package-archive',
      );

      if (!context.mounted) return;
      if (result.type != ResultType.done) {
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 7),
            content: Text(
              'No se pudo abrir el instalador: ${result.message}. '
              'Verifica que Android permita instalar aplicaciones desde esta fuente.',
            ),
          ),
        );
      }
    } on SocketException catch (e) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Sin conexión para actualizar: ${e.message}')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 7),
          content: Text('Error al comprobar actualización: $e'),
        ),
      );
    }
  }
}
