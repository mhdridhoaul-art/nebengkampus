import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(
    MaterialApp(
      title: 'NebengKampus',
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: const RidesPage(),
    ),
  );
}

class RidesPage extends StatefulWidget {
  const RidesPage({super.key});

  @override
  State<RidesPage> createState() => _RidesState();
}

class _RidesState extends State<RidesPage> {
  static const base = String.fromEnvironment('API_BASE');

  bool driver = false;
  bool busy = false;
  List rides = [];
  String message = '';

  final stops = <int, String>{};
  final origin = TextEditingController(text: 'Simpang Melati');
  final destination = TextEditingController(text: 'Gerbang Utama Kampus');
  final pickup = TextEditingController(text: 'Halte Melati, Minimarket Simpang');
  final seats = TextEditingController(text: '2');
  final fee = TextEditingController(text: '5000');

  DateTime depart = DateTime.now().add(const Duration(days: 1));

  Uri api(String path) {
    if (base.isEmpty) {
      return Uri.base.resolve('/api/$path');
    }
    return Uri.parse('$base/$path');
  }

  @override
  void initState() {
    super.initState();
    refresh();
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

      if (response.statusCode != 200) {
        throw Exception('Gagal memuat perjalanan.');
      }

      final data = jsonDecode(response.body) as List;
      if (mounted) {
        setState(() => rides = data);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          message = 'Gagal memuat perjalanan. Periksa koneksi lalu segarkan.';
        });
      }
    }
  }

  Future<void> submit(
    String path,
    Map data,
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
          : await http.post(
              api(path),
              headers: headers,
              body: jsonEncode(data),
            );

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
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> pickTime() async {
    final now = DateTime.now();

    final day = await showDatePicker(
      context: context,
      initialDate: depart.isBefore(now) ? now : depart,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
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
  }) {
    return Padding(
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
  }

  Widget offer() {
    return Column(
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
              : () => submit(
                    'rides',
                    {
                      'origin': origin.text.trim(),
                      'destination': destination.text.trim(),
                      'stops': pickup.text
                          .split(',')
                          .map((stop) => stop.trim())
                          .toList(),
                      'depart': depart.toUtc().toIso8601String(),
                      'seats': int.tryParse(seats.text),
                      'fee': int.tryParse(fee.text),
                    },
                    'Perjalanan Raka diterbitkan.',
                  ),
          child: const Text('Terbitkan perjalanan'),
        ),
      ],
    );
  }

  Widget ride(Map rideData) {
    final id = rideData['id'] as int;
    final choices = List<String>.from(rideData['stops']);
    final stop = stops[id] ?? choices.first;
    final booked = rideData['booked'];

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
                items: choices
                    .map(
                      (choice) => DropdownMenuItem(
                        value: choice,
                        child: Text(choice),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => stops[id] = value);
                  }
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('NebengKampus'),
        actions: [
          IconButton(
            tooltip: 'Segarkan perjalanan',
            icon: const Icon(Icons.refresh),
            onPressed: refresh,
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
}