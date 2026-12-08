import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(MaterialApp(
  title: 'NebengKampus',
  theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
  home: const RidesPage(),
));

class RidesPage extends StatefulWidget {
  const RidesPage({super.key});
  @override
  State<RidesPage> createState() => _RidesState();
}

class _RidesState extends State<RidesPage> {
  static const base = String.fromEnvironment('API_BASE');
  Uri api(String path) => base.isEmpty ? Uri.base.resolve('/api/$path') : Uri.parse('$base/$path');
  bool driver = false, busy = false;
  List rides = [];
  String message = '';
  final stops = <int,String>{};
  final origin = TextEditingController(text: 'Simpang Melati');
  final destination = TextEditingController(text: 'Gerbang Utama Kampus');
  final pickup = TextEditingController(text: 'Halte Melati, Minimarket Simpang');
  final seats = TextEditingController(text: '2');
  final fee = TextEditingController(text: '5000');
  DateTime depart = DateTime.now().add(const Duration(days: 1));

  @override
  void initState() { super.initState(); refresh(); }
  @override
  void dispose() {
    for (final item in [origin,destination,pickup,seats,fee]) { item.dispose(); }
    super.dispose();
  }
  Future<void> refresh() async {
    try {
      final response = await http.get(api('rides'),headers:{'Accept':'application/json'});
      if(response.statusCode != 200) throw Exception();
      final data = jsonDecode(response.body) as List;
      if(mounted) setState(()=>rides=data);
    } catch (_) { if(mounted) setState(()=>message='Gagal memuat perjalanan. Periksa koneksi lalu segarkan.'); }
  }
  Future<void> submit(String path, Map data, String success, {bool cancel=false}) async {
    if(busy) return;
    setState(()=>busy=true);
    try {
      final headers={'Accept':'application/json','Content-Type':'application/json'};
      final response=cancel ? await http.delete(api(path),headers:headers)
          : await http.post(api(path),headers:headers,body:jsonEncode(data));
      if(!mounted) return;
      setState(()=>message=response.statusCode<300 ? success : 'Permintaan gagal. Periksa isian atau ketersediaan kursi.');
      await refresh();
    } catch (_) { if(mounted) setState(()=>message='Koneksi terputus. Segarkan untuk melihat hasil.'); }
    finally { if(mounted) setState(()=>busy=false); }
  }
  Future<void> pickTime() async {
    final now=DateTime.now();
    final day=await showDatePicker(context:context,initialDate:depart.isBefore(now)?now:depart,firstDate:DateTime(now.year,now.month,now.day),lastDate:DateTime(now.year+2));
    if(day==null || !mounted) return;
    final clock=await showTimePicker(context:context,initialTime:TimeOfDay.fromDateTime(depart));
    if(clock!=null && mounted) setState(()=>depart=DateTime(day.year,day.month,day.day,clock.hour,clock.minute));
  }
  String format(DateTime t)=>MaterialLocalizations.of(context).formatMediumDate(t)+' · '+TimeOfDay.fromDateTime(t).format(context);
  Widget field(String label,TextEditingController c,{bool number=false}) => Padding(
    padding:const EdgeInsets.symmetric(vertical:6),child:TextField(controller:c,keyboardType:number?TextInputType.number:TextInputType.text,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder())));
  Widget offer()=>Column(children:[
    field('Berangkat dari',origin),field('Tujuan',destination),field('Titik jemput (pisahkan dengan koma)',pickup),
    field('Kursi (1–6)',seats,number:true),field('Iuran BBM per orang (Rp)',fee,number:true),
    TextButton(onPressed:pickTime,child:Text('Keberangkatan · ${format(depart)}')),
    FilledButton(onPressed:busy?null:()=>submit('rides',{'origin':origin.text.trim(),'destination':destination.text.trim(),'stops':pickup.text.split(',').map((s)=>s.trim()).toList(),'depart':depart.toUtc().toIso8601String(),'seats':int.tryParse(seats.text),'fee':int.tryParse(fee.text)},'Perjalanan Raka diterbitkan.'),child:const Text('Terbitkan perjalanan'))]);
  Widget ride(Map r) {
    final id=r['id'] as int, choices=List<String>.from(r['stops']);
    final stop=stops[id]??choices.first,booked=r['booked'];
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text("${r['origin']} → ${r['destination']}",style:Theme.of(context).textTheme.titleLarge),
      Text(format(DateTime.parse(r['depart']).toLocal())),
      Text("${r['free']} kursi tersedia · Rp${r['fee']} / orang"),
      if(driver) Text('Pilihan jemput: ${choices.join(', ')}'),
      if(booked!=null) Text('Naya · Dijemput di $booked'),
      if(!driver && booked!=null) TextButton(onPressed:busy?null:()=>submit('rides/$id/book',{},'Pesanan dibatalkan.',cancel:true),child:const Text('Batalkan pesanan')),
      if(!driver && booked==null && r['free']>0) ...[
        DropdownButton<String>(isExpanded:true,value:stop,items:choices.map((s)=>DropdownMenuItem(value:s,child:Text(s))).toList(),onChanged:(s){if(s!=null)setState(()=>stops[id]=s);}),
        FilledButton(onPressed:busy?null:()=>submit('rides/$id/book',{'stop':stop},'Kursi Naya dipesan.'),child:const Text('Pesan 1 kursi'))]
    ])));
  }
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('NebengKampus'),actions:[IconButton(tooltip:'Segarkan perjalanan',icon:const Icon(Icons.refresh),onPressed:refresh)]),body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:720),child:ListView(padding:const EdgeInsets.all(16),children:[
    SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('Naya · Penumpang')),ButtonSegment(value:true,label:Text('Raka · Pengemudi'))],selected:{driver},onSelectionChanged:(s){setState(()=>driver=s.first);refresh();}),
    if(message.isNotEmpty) Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(message)),
    if(driver) offer(),
    const SizedBox(height:16),Text(driver?'Perjalanan Raka':'Cari tebengan',style:Theme.of(context).textTheme.headlineSmall),
    if(rides.isEmpty) const Text('Belum ada perjalanan. Pilih peran pengemudi untuk membuatnya.'),
    ...rides.map((r)=>ride(r as Map))
  ]))));
}
