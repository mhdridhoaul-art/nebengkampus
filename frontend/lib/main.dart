import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(
  MaterialApp(
    title: 'NebengKampus',
    theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
    home: const RidesPage(),
  ),
);

class RidesPage extends StatefulWidget {
  const RidesPage({super.key});

  @override
  State<RidesPage> createState() => _RidesState();
}

class _RidesState extends State<RidesPage> {
  static const base = String.fromEnvironment('API_BASE');

  bool driver = false;
  bool busy = false;
  bool pickupPointsFailed = false;
  String message = '';
  String? referenceName;
  List<dynamic> rides = [];

  final pickupPoints = <String, ({double latitude, double longitude})>{};
  final stops = <int, String>{};
  final origin = TextEditingController(text: 'Simpang Melati');
  final destination = TextEditingController(text: 'Gerbang Utama Kampus');
  final pickup = TextEditingController(text: 'Halte Melati, Minimarket Simpang');
  final seats = TextEditingController(text: '2');
  final fee = TextEditingController(text: '5000');
  DateTime depart = DateTime.now().add(const Duration(days: 1));

  Uri api(String path) => base.isEmpty
      ? Uri.base.resolve('/api/$path')
      : Uri.parse('$base/$path');

  @override
  void initState() {
    super.initState();
    refresh();
    loadPickupPoints();
  }

  @override
  void dispose() {
    for (final controller in [origin, destination, pickup, seats, fee]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final response = await http.get(
        api('rides'),
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode != 200) throw Exception();

      final data = jsonDecode(response.body) as List;
      if (mounted) setState(() => rides = data);
    } catch (_) {
      if (mounted) {
        setState(() {
          message = 'Gagal memuat perjalanan. Periksa koneksi lalu segarkan.';
        });
      }
    }
  }

  Future<void> loadPickupPoints() async {
    try {
      final response = await http.get(
        api('pickup-points'),
        headers: {'Accept': 'application/json'},
      );
      if (response.statusCode != 200) throw Exception();

      final points = <String, ({double latitude, double longitude})>{};
      for (final point in jsonDecode(response.body) as List) {
        points[point['name'] as String] = (
          latitude: double.parse(point['latitude'].toString()),
          longitude: double.parse(point['longitude'].toString()),
        );
      }

      if (!mounted) return;
      setState(() {
        pickupPoints
          ..clear()
          ..addAll(points);
        if (!pickupPoints.containsKey(referenceName)) referenceName = null;
        pickupPointsFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => pickupPointsFailed = true);
    }
  }

  String? nearestPickupLabel(List<String> choices) {
    final reference = pickupPoints[referenceName];
    if (reference == null) return null;

    const radians = math.pi / 180;
    final referenceLat = reference.latitude * radians;
    String? nearest;
    var shortestKm = double.infinity;

    for (final choice in choices) {
      final point = pickupPoints[choice];
      if (point == null) continue;

      final pointLat = point.latitude * radians;
      final latitudeTerm = math.sin((pointLat - referenceLat) / 2);
      final longitudeTerm = math.sin(
        (point.longitude - reference.longitude) * radians / 2,
      );
      final a = latitudeTerm * latitudeTerm +
          math.cos(referenceLat) *
              math.cos(pointLat) *
              longitudeTerm *
              longitudeTerm;
      final distance = 6371 * 2 * math.asin(math.sqrt(a.clamp(0.0, 1.0)));

      if (distance < shortestKm) {
        nearest = choice;
        shortestKm = distance;
      }
    }

    if (nearest == null) return 'Koordinat titik jemput belum tersedia.';
    final distanceLabel = shortestKm.toStringAsFixed(2).replaceAll('.', ',');
    return 'Titik jemput terdekat: $nearest · $distanceLabel km';
  }

  Future<void> submit(
    String path,
    Map<String, dynamic> data,
    String success, {
    bool cancel = false,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      final response = cancel
          ? await http.delete(api(path), headers: headers)
          : await http.post(api(path), headers: headers, body: jsonEncode(data));

      if (!mounted) return;
      setState(() {
        message = response.statusCode < 300
            ? success
            : 'Permintaan gagal. Periksa isian atau ketersediaan kursi.';
      });
      await refresh();
    } catch (_) {
      if (mounted) {
        setState(() {
          message = 'Koneksi terputus. Segarkan untuk melihat hasil.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickTime() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: depart.isBefore(now) ? now : depart,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (day == null || !mounted) return;

    final clock = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(depart),
    );
    if (clock == null || !mounted) return;

    setState(() {
      depart = DateTime(day.year, day.month, day.day, clock.hour, clock.minute);
    });
  }

  String format(DateTime time) {
    final tanggal = MaterialLocalizations.of(context).formatMediumDate(time);
    final jam = TimeOfDay.fromDateTime(time).format(context);
    return '$tanggal · $jam';
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget offer() => Column(
    children: [
      field('Berangkat dari', origin),
      field('Tujuan', destination),
      field('Titik jemput (pisahkan dengan koma)', pickup),
      field('Kursi (1–6)', seats, number: true),
      field('Iuran BBM per orang (Rp)', fee, number: true),
      TextButton(
        onPressed: pickTime,
        child: Text('Keberangkatan · ${format(depart)}'),
      ),
      FilledButton(
        onPressed: busy
            ? null
            : () => submit('rides', {
                'origin': origin.text.trim(),
                'destination': destination.text.trim(),
                'stops': pickup.text.split(',').map((stop) => stop.trim()).toList(),
                'depart': depart.toUtc().toIso8601String(),
                'seats': int.tryParse(seats.text),
                'fee': int.tryParse(fee.text),
              }, 'Perjalanan Raka diterbitkan.'),
        child: const Text('Terbitkan perjalanan'),
      ),
    ],
  );

  Widget ride(Map rideData) {
    final id = rideData['id'] as int;
    final choices = List<String>.from(rideData['stops']);
    final stop = stops[id] ?? choices.first;
    final booked = rideData['booked'];
    final nearby = driver ? null : nearestPickupLabel(choices);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "${rideData['origin']} → ${rideData['destination']}",
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(format(DateTime.parse(rideData['depart']).toLocal())),
            Text(
              "${rideData['free']} kursi tersedia · Rp${rideData['fee']} / orang",
            ),
            if (nearby != null) Text(nearby),
            if (driver) Text('Pilihan jemput: ${choices.join(', ')}'),
            if (booked != null) Text('Naya · Dijemput di $booked'),
            if (!driver && booked != null)
              TextButton(
                onPressed: busy
                    ? null
                    : () => submit(
                        'rides/$id/book',
                        {},
                        'Pesanan dibatalkan.',
                        cancel: true,
                      ),
                child: const Text('Batalkan pesanan'),
              ),
            if (!driver && booked == null && rideData['free'] > 0) ...[
              DropdownButton<String>(
                isExpanded: true,
                value: stop,
                items: [
                  for (final choice in choices)
                    DropdownMenuItem(value: choice, child: Text(choice)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => stops[id] = value);
                },
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () => submit(
                        'rides/$id/book',
                        {'stop': stop},
                        'Kursi Naya dipesan.',
                      ),
                child: const Text('Pesan 1 kursi'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('NebengKampus'),
      actions: [
        IconButton(
          tooltip: 'Segarkan perjalanan',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            refresh();
            loadPickupPoints();
          },
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Naya · Penumpang')),
                ButtonSegment(value: true, label: Text('Raka · Pengemudi')),
              ],
              selected: {driver},
              onSelectionChanged: (selected) {
                setState(() => driver = selected.first);
                refresh();
              },
            ),
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(message),
              ),
            if (driver) offer(),
            if (!driver && pickupPointsFailed)
              TextButton(
                onPressed: loadPickupPoints,
                child: const Text('Muat ulang lokasi acuan'),
              ),
            if (!driver && pickupPoints.isNotEmpty)
              DropdownButton<String>(
                isExpanded: true,
                hint: const Text('Pilih lokasi acuan'),
                value: referenceName,
                items: [
                  for (final name in pickupPoints.keys)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (name) => setState(() => referenceName = name),
              ),
            const SizedBox(height: 16),
            Text(
              driver ? 'Perjalanan Raka' : 'Cari tebengan',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (rides.isEmpty)
              const Text(
                'Belum ada perjalanan. Pilih peran pengemudi untuk membuatnya.',
              ),
            ...rides.map((item) => ride(item as Map)),
          ],
        ),
      ),
    ),
  );
}