// Integracion de funciones de pedidos, gastos, cigarros y cajillas
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FeatureProduct{final String name;final int packSize;final String supplier,presentation,destination;const FeatureProduct(this.name,this.packSize,this.supplier,this.presentation,this.destination);}
class FeatureDaySummary{final int expensesTotal,ordersPaid,cigaretteSales;const FeatureDaySummary({required this.expensesTotal,required this.ordersPaid,required this.cigaretteSales});}
class FeatureStore{
 static Future<SharedPreferences> get _p=>SharedPreferences.getInstance();
 static Future<List<Map<String,dynamic>>> _list(String key)async{final p=await _p;final raw=p.getString(key);if(raw==null)return [];try{return List<Map<String,dynamic>>.from((jsonDecode(raw) as List).map((e)=>Map<String,dynamic>.from(e)));}catch(_){return [];}}
 static Future<void> _save(String key,List<Map<String,dynamic>> v)async=>(await _p).setString(key,jsonEncode(v));
 static Future<FeatureDaySummary> summary()async{final expenses=await _list('feature_expenses'),orders=await _list('feature_orders'),cigs=await _list('feature_cigarettes');final p=await _p;final er=jsonDecode(p.getString('feature_cigarette_entries')??'{}');final or=jsonDecode(p.getString('feature_cigarette_opening')??'{}');final entries=Map<String,dynamic>.from(er);final opening=Map<String,dynamic>.from(or);int cigSales=0;for(final c in cigs){final name=c['name'];final sold=(int.tryParse('${opening[name]??c['stock']}')??0)+(int.tryParse('${entries[name]??0}')??0)-(int.tryParse('${c['stock']??0}')??0);cigSales+=sold*(int.tryParse('${c['price']??0}')??0);}return FeatureDaySummary(expensesTotal:expenses.fold(0,(s,e)=>s+(int.tryParse('${e['amount']??0}')??0)),ordersPaid:orders.fold(0,(s,e)=>s+(int.tryParse('${e['paid']??0}')??0)),cigaretteSales:cigSales);}
 static Future<List<Map<String,dynamic>>> cigarettesForClose()async{final cigs=await _list('feature_cigarettes');final p=await _p;final er=jsonDecode(p.getString('feature_cigarette_entries')??'{}');final or=jsonDecode(p.getString('feature_cigarette_opening')??'{}');final entries=Map<String,dynamic>.from(er);final opening=Map<String,dynamic>.from(or);return cigs.map((c)=>{...c,'opening':int.tryParse('${opening[c['name']]??c['stock']??0}')??0,'entries':int.tryParse('${entries[c['name']]??0}')??0}).toList();}
 static Future<List<Map<String,dynamic>>> ordersForPeriod(DateTime start, DateTime end) async {
  final orders = await _list('feature_orders');
  return orders.where((o) {
    final date = DateTime.tryParse('${o['date'] ?? ''}');
    return date != null && !date.isBefore(start) && date.isBefore(end);
  }).toList();
}
static Future<int> ordersPaidForPeriod(DateTime start, DateTime end) async {
  final orders = await ordersForPeriod(start, end);
  return orders.fold<int>(0, (s, o) => s + (int.tryParse('${o['paid'] ?? 0}') ?? 0));
}
static Future<void> setCigaretteClosing(Map<String,int> finals)async{final cigs=await _list('feature_cigarettes');for(final c in cigs){final name=c['name'].toString();if(finals.containsKey(name))c['stock']=finals[name];}await _save('feature_cigarettes',cigs);}
 static String _supplier(Map<String,dynamic> order) {
  final s=(order['supplier']??'').toString().trim().toLowerCase();
  if(s=='cervecería'||s=='cerveceria') return 'Cervecería';
  if(s=='gaseosas') return 'Gaseosas';
  if(s=='cigarros') return 'Cigarros';
  return s;
}
static Future<int> dailyPaidOrdersBySupplier(DateTime date,List<String> suppliers) async {
  final start=DateTime(date.year,date.month,date.day);
  final end=start.add(const Duration(days:1));
  final orders=await ordersForPeriod(start,end);
  return orders.where((o)=>suppliers.contains(_supplier(o))).fold<int>(0,(s,o)=>s+(int.tryParse('${o['paid']??0}')??0));
}
static Future<List<Map<String,dynamic>>> expensesForDate(DateTime date) async {
  final start=DateTime(date.year,date.month,date.day);
  final end=start.add(const Duration(days:1));
  final expenses=await _list('feature_expenses');
  return expenses.where((e){
    final d=DateTime.tryParse('${e['date']??''}');
    return d!=null&&!d.isBefore(start)&&d.isBefore(end);
  }).toList();
}
static Future<void> addServicePayment(Map<String,dynamic> payment) async {
  final all = await _list('feature_services');
  all.add(payment);
  await _save('feature_services', all);
}
static Future<List<Map<String,dynamic>>> allServices() async => _list('feature_services');
static Future<List<Map<String,dynamic>>> servicesForPeriod(DateTime start, DateTime end) async {
  final all = await allServices();
  return all.where((payment) {
    final paidAt = DateTime.tryParse(payment['paidAt']?.toString() ?? '');
    return paidAt != null && !paidAt.isBefore(start) && paidAt.isBefore(end);
  }).toList();
}
static Future<void> resetDay()async{final p=await _p;await _save('feature_expenses',[]);final cigs=await _list('feature_cigarettes');final opening=<String,int>{for(final c in cigs)c['name']:(int.tryParse('${c['stock']??0}')??0)};await p.setString('feature_cigarette_entries',jsonEncode(<String,int>{}));await p.setString('feature_cigarette_opening',jsonEncode(opening));}
}
class FeatureHubPage extends StatefulWidget{final List<FeatureProduct> products;final void Function(String,int) onWarehouseAdd;final VoidCallback onChanged;const FeatureHubPage({super.key,required this.products,required this.onWarehouseAdd,required this.onChanged});@override State<FeatureHubPage> createState()=>_FeatureHubState();}
class _FeatureHubState extends State<FeatureHubPage>{
 int tab=0;bool loading=true;List<Map<String,dynamic>> expenses=[],orders=[],cigs=[];Map<String,int> entries={},opening={};
 @override void initState(){super.initState();load();}
 Future<void> load()async{expenses=await FeatureStore._list('feature_expenses');orders=await FeatureStore._list('feature_orders');cigs=await FeatureStore._list('feature_cigarettes');final p=await FeatureStore._p;final a=jsonDecode(p.getString('feature_cigarette_entries')??'{}');final o=jsonDecode(p.getString('feature_cigarette_opening')??'{}');entries=Map<String,int>.from((a as Map).map((k,v)=>MapEntry(k,(v as num).toInt())));opening=Map<String,int>.from((o as Map).map((k,v)=>MapEntry(k,(v as num).toInt())));if(cigs.isEmpty){cigs=[{'name':'Moder','price':5,'stock':0,'packSize':20,'provider':'Cigarros'}];await save();}setState(()=>loading=false);}
 Future<void> save()async{await FeatureStore._save('feature_expenses',expenses);await FeatureStore._save('feature_orders',orders);await FeatureStore._save('feature_cigarettes',cigs);final p=await FeatureStore._p;await p.setString('feature_cigarette_entries',jsonEncode(entries));await p.setString('feature_cigarette_opening',jsonEncode(opening));}
 Future<void> addExpense()async{final concept=TextEditingController(),amount=TextEditingController(),obs=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(_)=>AlertDialog(title:const Text('Registrar gasto'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:concept,decoration:const InputDecoration(labelText:'Concepto')),TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Monto C\$')),TextField(controller:obs,decoration:const InputDecoration(labelText:'Observación'))]),actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Guardar'))]));if(ok==true&&(int.tryParse(amount.text)??0)>0&&concept.text.trim().isNotEmpty){expenses.add({'concept':concept.text.trim(),'amount':int.parse(amount.text),'observation':obs.text.trim(),'date':DateTime.now().toIso8601String()});await save();setState((){});widget.onChanged();}concept.dispose();amount.dispose();obs.dispose();}
 Future<void> addOrder() async {
  String? selectedSupplier;
  final paid=TextEditingController(),obs=TextEditingController();
  final cases={for(final p in widget.products)p.name:TextEditingController(text:'0')};
  final cigUnits={for(final c in cigs)c['name']:TextEditingController(text:'0')};
  String supplierOf(String value) {
   final s=value.trim().toLowerCase();
   if(s=='cervecería'||s=='cerveceria') return 'Cervecería';
   if(s=='gaseosa'||s=='gaseosas') return 'Gaseosas';
   if(s=='cigarro'||s=='cigarros') return 'Cigarros';
   return value.trim();
  }
  final ok=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
   builder:(dialogContext,setDialogState)=>AlertDialog(
    title:const Text('Registrar pedido'),
    content:SizedBox(width:500,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
     DropdownButtonFormField<String>(
      value:selectedSupplier,
      decoration:const InputDecoration(labelText:'Proveedor'),
      hint:const Text('Seleccionar proveedor'),
      items:const[DropdownMenuItem(value:'Cervecería',child:Text('Cervecería')),DropdownMenuItem(value:'Gaseosas',child:Text('Gaseosa')),DropdownMenuItem(value:'Cigarros',child:Text('Cigarros'))],
      onChanged:(v)=>setDialogState(()=>selectedSupplier=v),
     ),
     const SizedBox(height:8),
     if(selectedSupplier!=null)
      ...widget.products.where((p)=>supplierOf(p.supplier)==selectedSupplier).map((p)=>TextField(controller:cases[p.name],keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'${p.name} — ${p.presentation} (${p.packSize} unidades)'))),
     if(selectedSupplier=='Cigarros') ...[
      if(cigs.isNotEmpty) const Divider(),
      if(cigs.isNotEmpty) const Text('Productos de cigarros',style:TextStyle(fontWeight:FontWeight.bold)),
      ...cigs.map((c)=>TextField(controller:cigUnits[c['name']],keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'Paquetes de ${c['name']} (${c['packSize'] ?? 20} unidades)'))),
     ],
     TextField(controller:paid,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Total pagado C\$')),
     TextField(controller:obs,decoration:const InputDecoration(labelText:'Observación')),
    ]))),
    actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('Guardar'))],
   ),
  ));
  if(ok==true&&selectedSupplier!=null){
   final wc=<String,int>{};
   for(final p in widget.products.where((p)=>supplierOf(p.supplier)==selectedSupplier)){
    final n=int.tryParse(cases[p.name]!.text)??0;
    if(n>0){wc[p.name]=n;widget.onWarehouseAdd(p.name,n*p.packSize);}
   }
   if(selectedSupplier=='Cigarros'){
    for(final c in cigs){
     final packages=int.tryParse(cigUnits[c['name']]!.text)??0;
     final units=packages*(int.tryParse('${c['packSize'] ?? 20}')??20);
     if(packages>0){c['stock']=(int.tryParse('${c['stock']??0}')??0)+units;entries[c['name']]=(entries[c['name']]??0)+units;}
    }
   }
   final cigPackages=<String,int>{};
   if(selectedSupplier=='Cigarros'){for(final c in cigs){final packages=int.tryParse(cigUnits[c['name']]!.text)??0;if(packages>0)cigPackages[c['name'].toString()]=packages;}}
   orders.add({'supplier':selectedSupplier,'paid':int.tryParse(paid.text)??0,'cases':wc,'cigPackages':cigPackages,'date':DateTime.now().toIso8601String(),'observation':obs.text.trim()});
   await save();setState((){});widget.onChanged();
  }
  for(final c in cases.values)c.dispose();for(final c in cigUnits.values)c.dispose();paid.dispose();obs.dispose();
 }
 Future<void> addCigarette()async{final name=TextEditingController(),price=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(_)=>AlertDialog(title:const Text('Nuevo producto de cigarros'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Nombre')),TextField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Precio de venta C\$'))]),actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Guardar'))]));if(ok==true&&name.text.trim().isNotEmpty){cigs.add({'name':name.text.trim(),'price':int.tryParse(price.text)??0,'stock':0,'packSize':20,'provider':'Cigarros'});opening[name.text.trim()]=0;entries[name.text.trim()]=0;await save();setState((){});}name.dispose();price.dispose();}
 Widget expensesTab()=>ListView(padding:const EdgeInsets.all(16),children:[FilledButton.icon(onPressed:addExpense,icon:const Icon(Icons.add),label:const Text('Registrar gasto')),const SizedBox(height:12),...expenses.reversed.map((e)=>Card(child:ListTile(title:Text(e['concept']??''),subtitle:Text(e['observation']??''),trailing:Text('C\$${e['amount']}')))),if(expenses.isEmpty)const Text('No hay gastos registrados.')]);
 Future<void> showOrderDetails(Map<String,dynamic> order)async{final date=DateTime.tryParse('${order['date']??''}');final cases=Map<String,dynamic>.from(order['cases']??{});final cigPackages=Map<String,dynamic>.from(order['cigPackages']??{});final items=<Widget>[];for(final entry in cases.entries){final matches=widget.products.where((p)=>p.name==entry.key).toList();final product=matches.isEmpty?null:matches.first;final count=(entry.value as num?)?.toInt()??0;items.add(ListTile(dense:true,title:Text(entry.key),subtitle:Text(product==null?'': '${product.presentation} • ${product.packSize} unidades por presentación'),trailing:Text('$count ${product?.presentation??'presentaciones'}')));}for(final entry in cigPackages.entries){final count=(entry.value as num?)?.toInt()??0;items.add(ListTile(dense:true,title:Text(entry.key),subtitle:const Text('Paquetes de cigarros'),trailing:Text('$count paquetes')));}await showDialog<void>(context:context,builder:(_)=>AlertDialog(title:Text('Detalle del pedido — ${order['supplier']??''}'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[Text(date==null?'Fecha no disponible':'Fecha: ${DateFormat('dd/MM/yyyy • HH:mm').format(date)}'),const SizedBox(height:8),Text("Total pagado: C\${order['paid']??0}",style:const TextStyle(fontWeight:FontWeight.bold)),const Divider(),const Text('Productos solicitados',style:TextStyle(fontWeight:FontWeight.bold)),if(items.isEmpty)const Text('El pedido no tiene cantidades de productos registradas.'),...items,if('${order['observation']??''}'.trim().isNotEmpty) ...[const Divider(),Text('Observación: ${order['observation']}')]])),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cerrar'))]));}
 Widget ordersTab()=>ListView(padding:const EdgeInsets.all(16),children:[FilledButton.icon(onPressed:addOrder,icon:const Icon(Icons.add_shopping_cart),label:const Text('Registrar pedido')),const SizedBox(height:12),...orders.reversed.map((o)=>Card(child:ListTile(onTap:()=>showOrderDetails(o),title:Text((o['supplier']??'').toString().isEmpty?'Pedido':'Pedido — ${o['supplier']}'),subtitle:Text("Pagado C\${o['paid']} • Toca para ver el detalle"),trailing:const Icon(Icons.receipt_long)))),if(orders.isEmpty)const Text('No hay pedidos registrados.')]);
 Widget cigTab()=>ListView(padding:const EdgeInsets.all(16),children:[FilledButton.icon(onPressed:addCigarette,icon:const Icon(Icons.add),label:const Text('Agregar producto de cigarros')),const SizedBox(height:12),...cigs.map((c)=>Card(child:ListTile(title:Text(c['name']),subtitle:Text('Existencia: ${c['stock']} • Inicial: ${opening[c['name']]??c['stock']} • Entradas: ${entries[c['name']]??0}'),trailing:Text('C\$${c['price']}'))))]);
 @override Widget build(BuildContext context){if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));final pages=[ordersTab(),expensesTab(),cigTab()];return Scaffold(appBar:AppBar(title:const Text('Pedidos, gastos y cigarros')),body:pages[tab],bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),destinations:const[NavigationDestination(icon:Icon(Icons.inventory_2),label:'Pedidos'),NavigationDestination(icon:Icon(Icons.money_off),label:'Gastos'),NavigationDestination(icon:Icon(Icons.smoking_rooms),label:'Cigarros')]));}
}


class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});
  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  bool loading = true;
  List<Map<String,dynamic>> payments = [];
  static const services = <String,IconData>{
    'Luz eléctrica': Icons.lightbulb_outline,
    'Agua': Icons.water_drop_outlined,
    'Internet': Icons.wifi,
  };

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    payments = await FeatureStore.allServices();
    if (mounted) setState(() => loading = false);
  }

  String monthLabel(DateTime date) => const ['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'][date.month - 1] + ' ' + date.year.toString();

  Future<void> register(String service) async {
    final amount = TextEditingController();
    DateTime receiptMonth = DateTime(DateTime.now().year, DateTime.now().month);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Pago de ' + service),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amount,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: false),
                  decoration: const InputDecoration(
                    labelText: 'Monto pagado',
                    prefixText: 'C\$ ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 18),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month),
                  title: const Text('Mes del recibo'),
                  subtitle: Text(monthLabel(receiptMonth)),
                  trailing: const Icon(Icons.edit_calendar),
                  onTap: () async {
                    final chosen = await showDatePicker(
                      context: dialogContext,
                      initialDate: receiptMonth,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                      initialDatePickerMode: DatePickerMode.year,
                      helpText: 'Selecciona el mes del recibo',
                    );
                    if (chosen != null) {
                      setDialogState(() => receiptMonth = DateTime(chosen.year, chosen.month));
                    }
                  },
                ),
                const SizedBox(height: 6),
                const Text('El gasto se asignará a la quincena en que guardes el pago, no al mes del recibo.'),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext,false), child: const Text('Cancelar')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext,true),
              icon: const Icon(Icons.save),
              label: const Text('Guardar pago'),
            ),
          ],
        ),
      ),
    );
    final value = int.tryParse(amount.text.trim()) ?? 0;
    amount.dispose();
    if (saved != true || value <= 0) return;
    await FeatureStore.addServicePayment({
      'service': service,
      'amount': value,
      'receiptMonth': DateFormat('yyyy-MM').format(receiptMonth),
      'paidAt': DateTime.now().toIso8601String(),
    });
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final columns = width >= 560 ? 3 : 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Servicios básicos')),
      body: loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Registrar un pago', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              const Text('Selecciona el servicio y registra el monto y el mes del recibo.'),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: width >= 560 ? 1.65 : 2.8,
                children: services.entries.map((entry) => Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => register(entry.key),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(radius: 25, child: Icon(entry.value,size:27)),
                          const SizedBox(width: 14),
                          Expanded(child: Text(entry.key,style: const TextStyle(fontSize:17,fontWeight:FontWeight.w600))),
                          const Icon(Icons.add_circle_outline),
                        ],
                      ),
                    ),
                  ),
                )).toList(),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(child: Text('Pagos registrados',style: Theme.of(context).textTheme.titleLarge)),
                  Text(payments.length.toString()),
                ],
              ),
              const SizedBox(height: 8),
              if (payments.isEmpty)
                const Card(child: Padding(padding: EdgeInsets.all(20),child: Center(child: Text('Todavía no hay pagos registrados.')))),
              ...payments.reversed.map((payment) {
                final paidAt = DateTime.tryParse(payment['paidAt']?.toString() ?? '');
                final receipt = payment['receiptMonth']?.toString() ?? '';
                final month = DateTime.tryParse(receipt + '-01');
                final service = payment['service']?.toString() ?? 'Servicio';
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Icon(services[service] ?? Icons.receipt_long)),
                    title: Text(service),
                    subtitle: Text('Recibo: ' + (month == null ? receipt : monthLabel(month)) +
                      (paidAt == null ? '' : ' • Pagado: ' + DateFormat('dd/MM/yyyy').format(paidAt))),
                    trailing: Text('C\$' + (payment['amount'] ?? 0).toString(),style: const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
                  ),
                );
              }),
            ],
          ),
    );
  }
}
