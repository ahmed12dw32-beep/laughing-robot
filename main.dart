import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MizaniatyApp());
}

class FinanceDb {
  static Database? _db;
  static Future<Database> get db async {
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'mizaniaty.db');
    _db = await openDatabase(path, version: 1, onCreate: (d, v) async {
      await d.execute('''CREATE TABLE transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount INTEGER NOT NULL,
        kind TEXT NOT NULL,
        category TEXT NOT NULL,
        member TEXT NOT NULL,
        account TEXT NOT NULL,
        note TEXT NOT NULL,
        created_at TEXT NOT NULL
      )''');
      await d.execute('''CREATE TABLE members(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE
      )''');
      await d.execute('''CREATE TABLE accounts(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        opening_balance INTEGER NOT NULL DEFAULT 0
      )''');
      await d.insert('members', {'name': 'المستخدم الرئيسي'});
      await d.insert('members', {'name': 'مصروف مشترك'});
      await d.insert('accounts', {'name': 'نقداً', 'opening_balance': 0});
      await d.insert('accounts', {'name': 'بطاقة مصرفية', 'opening_balance': 0});
      await d.insert('accounts', {'name': 'محفظة إلكترونية', 'opening_balance': 0});
    });
    return _db!;
  }

  static Future<void> add(Map<String, Object?> row) async {
    final d = await db;
    await d.insert('transactions', row);
  }

  static Future<List<Map<String, Object?>>> all() async {
    final d = await db;
    return d.query('transactions', orderBy: 'created_at DESC, id DESC');
  }

  static Future<List<Map<String, Object?>>> members() async {
    final d = await db;
    return d.query('members', orderBy: 'id');
  }

  static Future<void> addMember(String name) async {
    final d = await db;
    await d.insert('members', {'name': name}, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}

class MizaniatyApp extends StatelessWidget {
  const MizaniatyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ميزانيتي',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1C5360)),
      useMaterial3: true,
      fontFamily: 'Roboto',
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  List<Map<String, Object?>> rows = [];
  List<Map<String, Object?>> members = [];
  final money = NumberFormat('#,##0', 'en_US');

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    final r = await FinanceDb.all();
    final m = await FinanceDb.members();
    if (mounted) setState(() { rows = r; members = m; });
  }

  int get income => rows.where((x) => x['kind'] == 'income').fold(0, (s, x) => s + (x['amount'] as int));
  int get expense => rows.where((x) => x['kind'] == 'expense').fold(0, (s, x) => s + (x['amount'] as int));
  String fmt(int n) => '${money.format(n)} د.ع';

  Future<void> addTransaction() async {
    final amount = TextEditingController();
    final note = TextEditingController();
    String kind = 'expense', category = 'الطعام', member = 'المستخدم الرئيسي', account = 'نقداً';
    final categories = ['الطعام','المنزل','السيارة','الصحة','التعليم','الفواتير','التسوق','الترفيه','أخرى'];
    final names = members.map((e) => e['name'] as String).toList();
    await showModalBottomSheet(context: context, isScrollControlled: true, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.only(left: 20,right: 20,top: 20,bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('إضافة عملية مالية', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 12),
          SegmentedButton<String>(segments: const [ButtonSegment(value:'expense',label:Text('مصروف')),ButtonSegment(value:'income',label:Text('إيراد'))], selected:{kind}, onSelectionChanged:(v)=>setSheet(()=>kind=v.first)),
          const SizedBox(height: 10),
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'المبلغ بالدينار العراقي',border:OutlineInputBorder())),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value:category, decoration:const InputDecoration(labelText:'التصنيف',border:OutlineInputBorder()), items:categories.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(), onChanged:(v)=>setSheet(()=>category=v!)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value:member, decoration:const InputDecoration(labelText:'صاحب العملية',border:OutlineInputBorder()), items:names.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(), onChanged:(v)=>setSheet(()=>member=v!)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value:account, decoration:const InputDecoration(labelText:'مصدر الأموال',border:OutlineInputBorder()), items:['نقداً','بطاقة مصرفية','محفظة إلكترونية'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(), onChanged:(v)=>setSheet(()=>account=v!)),
          const SizedBox(height: 10),
          TextField(controller:note,decoration:const InputDecoration(labelText:'ملاحظة (اختياري)',border:OutlineInputBorder())),
          const SizedBox(height: 14),
          FilledButton(onPressed:() async {
            final n = int.tryParse(amount.text.replaceAll(',','').trim());
            if (n == null || n <= 0) return;
            await FinanceDb.add({'amount':n,'kind':kind,'category':category,'member':member,'account':account,'note':note.text.trim(),'created_at':DateTime.now().toIso8601String()});
            if (ctx.mounted) Navigator.pop(ctx);
            await refresh();
          }, child:const Text('حفظ العملية'))
        ])),
      ));
    });
  }

  Future<void> addMember() async {
    final c = TextEditingController();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('إضافة فرد من الأسرة'),
      content:TextField(controller:c,autofocus:true,decoration:const InputDecoration(hintText:'اسم الفرد')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),FilledButton(onPressed:() async {if(c.text.trim().isNotEmpty) await FinanceDb.addMember(c.text.trim()); if(ctx.mounted) Navigator.pop(ctx); await refresh();},child:const Text('إضافة'))],
    ));
  }

  Widget dashboard() => ListView(padding:const EdgeInsets.all(16),children:[
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:const Color(0xFF173B49),borderRadius:BorderRadius.circular(22)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('الرصيد المحسوب من العمليات المسجلة',style:TextStyle(color:Colors.white70)),
      const SizedBox(height:8),
      Text(fmt(income-expense),style:const TextStyle(color:Colors.white,fontSize:27,fontWeight:FontWeight.bold)),
      const SizedBox(height:18),
      Row(children:[Expanded(child:stat('الإيرادات',fmt(income),Colors.lightGreenAccent)),Expanded(child:stat('المصروفات',fmt(expense),Colors.orangeAccent))])
    ])),
    const SizedBox(height:18),
    Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text('آخر العمليات',style:Theme.of(context).textTheme.titleLarge),TextButton(onPressed:()=>setState(()=>tab=1),child:const Text('عرض الكل'))]),
    if(rows.isEmpty) const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('لا توجد عمليات بعد. ابدأ بإضافة أول عملية مالية.')))
    else ...rows.take(8).map((x)=>transactionTile(x)),
  ]);

  Widget stat(String label,String value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label,style:const TextStyle(color:Colors.white70)),Text(value,style:TextStyle(color:color,fontWeight:FontWeight.bold,fontSize:14))]);

  Widget transactionTile(Map<String,Object?> x) {
    final isIncome=x['kind']=='income';
    final date=DateTime.tryParse(x['created_at'] as String? ?? '');
    return Card(elevation:0,child:ListTile(
      leading:CircleAvatar(child:Icon(isIncome?Icons.south_west:Icons.north_east)),
      title:Text('${x['category']} • ${x['member']}'),
      subtitle:Text('${x['account']}${date==null?'':' • ${DateFormat('yyyy/MM/dd').format(date)}'}'),
      trailing:Text('${isIncome?'+':'−'} ${fmt(x['amount'] as int)}',style:TextStyle(fontWeight:FontWeight.bold,color:isIncome?Colors.green:Colors.red)),
    ));
  }

  Widget transactionsPage()=>ListView(padding:const EdgeInsets.all(16),children:[
    Text('سجل العمليات',style:Theme.of(context).textTheme.headlineSmall),
    const SizedBox(height:10),
    if(rows.isEmpty) const Text('لم تسجل أي عمليات بعد.') else ...rows.map(transactionTile)
  ]);

  Widget reportsPage() {
    final now=DateTime.now();
    int sumFor(DateTime start,DateTime end,String kind)=>rows.where((x){final d=DateTime.tryParse(x['created_at'] as String? ?? '');return d!=null && !d.isBefore(start) && d.isBefore(end) && x['kind']==kind;}).fold(0,(s,x)=>s+(x['amount'] as int));
    final monthStart=DateTime(now.year,now.month);
    final weekStart=now.subtract(Duration(days:now.weekday-1));
    final yearStart=DateTime(now.year);
    return ListView(padding:const EdgeInsets.all(16),children:[
      Text('التقارير المالية',style:Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height:12),
      reportCard('هذا الأسبوع',sumFor(DateTime(weekStart.year,weekStart.month,weekStart.day),now.add(const Duration(days:1)),'expense')),
      reportCard('هذا الشهر',sumFor(monthStart,DateTime(now.year,now.month+1),'expense')),
      reportCard('هذه السنة',sumFor(yearStart,DateTime(now.year+1),'expense')),
      const SizedBox(height:8),
      const Text('تعرض هذه النسخة إجماليات المصروفات المسجلة محلياً. ستضاف الرسوم البيانية والمقارنات التفصيلية في التحديثات التالية.')
    ]);
  }

  Widget reportCard(String title,int value)=>Card(child:ListTile(title:Text(title),subtitle:const Text('إجمالي المصروفات'),trailing:Text(fmt(value),style:const TextStyle(fontWeight:FontWeight.bold))));

  Widget familyPage()=>ListView(padding:const EdgeInsets.all(16),children:[
    Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text('أفراد الأسرة',style:Theme.of(context).textTheme.headlineSmall),FilledButton.tonalIcon(onPressed:addMember,icon:const Icon(Icons.person_add),label:const Text('إضافة'))]),
    const SizedBox(height:12),
    ...members.map((m){final name=m['name'] as String;final total=rows.where((x)=>x['kind']=='expense'&&x['member']==name).fold(0,(s,x)=>s+(x['amount'] as int));return Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.person)),title:Text(name),subtitle:const Text('إجمالي المصروفات المسجلة'),trailing:Text(fmt(total),style:const TextStyle(fontWeight:FontWeight.bold))));})
  ]);

  @override
  Widget build(BuildContext context) {
    final pages=[dashboard(),transactionsPage(),reportsPage(),familyPage()];
    return Directionality(textDirection:TextDirection.rtl,child:Scaffold(
      appBar:AppBar(title:const Text('ميزانيتي'),centerTitle:false,actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')]),
      body:pages[tab],
      floatingActionButton:FloatingActionButton.extended(onPressed:addTransaction,icon:const Icon(Icons.add),label:const Text('إضافة عملية')),
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [
        NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'الرئيسية'),
        NavigationDestination(icon:Icon(Icons.receipt_long_outlined),label:'العمليات'),
        NavigationDestination(icon:Icon(Icons.bar_chart_outlined),label:'التقارير'),
        NavigationDestination(icon:Icon(Icons.people_outline),label:'العائلة'),
      ]),
    ));
  }
}
