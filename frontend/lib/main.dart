import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

part 'account.dart';

const ink = Color(0xff102f3e);
const teal = Color(0xff006b60);
const mint = Color(0xffe7f6f0);
const border = Color(0xffd7e4e4);

void main() => runApp(
  MaterialApp(
    title: 'NebengKampus',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: teal)
          .copyWith(primary: teal, onSurface: ink, surface: Colors.white),
      scaffoldBackgroundColor: const Color(0xfff3f7f8),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: border),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(120, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    home: const AccountGate(),
  ),
);

typedef Coordinates = ({double latitude, double longitude});
typedef NearestStop = ({String name, double km});

String placeKey(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

double haversineKm(Coordinates from, Coordinates to) {
  const radians = math.pi / 180;
  final lat1 = from.latitude * radians;
  final lat2 = to.latitude * radians;
  final sinLat = math.sin((lat2 - lat1) / 2);
  final sinLon = math.sin((to.longitude - from.longitude) * radians / 2);
  final a = sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLon * sinLon;
  return 6371 * 2 * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
}

String distanceText(double? km) {
  if (km == null) return 'Koordinat belum tersedia';
  if (km > 0 && km < 0.005) return '< 0,01 km';
  return '${km.toStringAsFixed(2).replaceAll('.', ',')} km';
}

class RideOption {
  RideOption(this.data, Map<String, double> distances) {
    choices = List<String>.from(data['stops']).toSet().toList();
    destinationKm = distances[placeKey(data['destination'])];
    // Simpan ejaan asli titik jemput untuk validasi pemesanan di Laravel.
    for (final name in choices) {
      final km = distances[placeKey(name)];
      if (km != null && (nearest == null || km < nearest!.km)) {
        nearest = (name: name, km: km);
      }
    }
  }

  final Map<String, dynamic> data;
  late final List<String> choices;
  late final double? destinationKm;
  NearestStop? nearest;
  int get id => data['id'];
  int get free => data['free'];
  DateTime get depart => DateTime.parse(data['depart']);

  static int compare(RideOption a, RideOption b) {
    if ((a.free > 0) != (b.free > 0)) return a.free > 0 ? -1 : 1;
    final byDistance = (a.nearest?.km ?? double.infinity).compareTo(
      b.nearest?.km ?? double.infinity,
    );
    if (byDistance != 0) return byDistance;
    final byTime = a.depart.compareTo(b.depart);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }
}

class RidesPage extends StatefulWidget {
  final Map<String, dynamic> session;
  final VoidCallback onExit;
  const RidesPage({super.key, required this.session, required this.onExit});

  @override
  State<RidesPage> createState() => _RidesState();
}

class _RidesState extends State<RidesPage> {
  Map<String, String> get authHeaders => {
    'Accept': 'application/json',
    'Authorization': 'Bearer ${widget.session["token"]}',
  };
  Future<void> profile() async {
    final user = widget.session['user'];
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profil saya'),
        content: Text("${user['name']}\nNIM ${user['nim']}\n${user['email']}"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tutup'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (!mounted || exit != true) return;
    setState(() => busy = true);
    try {
      final response = await http
          .post(api('logout'), headers: authHeaders)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 401 || response.statusCode ~/ 100 == 2) {
        if (mounted) widget.onExit();
        return;
      }
      throw Exception();
    } catch (_) {
      if (mounted) {
        setState(
          () => message = 'Gagal keluar. Periksa koneksi dan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool driver = false;
  bool busy = false;
  bool pickupPointsFailed = false;
  String message = '';
  bool loading = true;
  int loadId = 0;
  String? referenceName;
  List<dynamic> rides = [];

  final pickupPoints = <String, Coordinates>{};
  final stops = <int, String>{};
  final origin = TextEditingController(text: 'Royal Plaza');
  final destination = TextEditingController(text: 'UNESA Ketintang');
  final pickup = TextEditingController(text: 'Royal Plaza');
  final seats = TextEditingController(text: '2');
  final fee = TextEditingController(text: '5000');
  DateTime depart = DateTime.now().add(const Duration(days: 1));

  Uri api(String path) => accountApi(path);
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
    final requestId = ++loadId;
    try {
      final response = await http.get(api('rides'), headers: authHeaders);
      if (response.statusCode == 401) {
        if (mounted) widget.onExit();
        return;
      }
      if (response.statusCode != 200) throw Exception();

      final data = jsonDecode(response.body) as List;
      if (mounted && requestId == loadId) {
        setState(() {
          rides = data;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted && requestId == loadId) {
        setState(() {
          loading = false;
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

      final points = <String, Coordinates>{};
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

  Future<void> submit(
    String path,
    Map<String, dynamic> data,
    String success, {
    bool cancel = false,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final headers = {...authHeaders, 'Content-Type': 'application/json'};
      final response = cancel
          ? await http.delete(api(path), headers: headers)
          : await http.post(
              api(path),
              headers: headers,
              body: jsonEncode(data),
            );

      if (!mounted) return;
      if (response.statusCode == 401) {
        widget.onExit();
        return;
      }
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
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final wib = time.toUtc().add(const Duration(hours: 7));
    final hour = wib.hour.toString().padLeft(2, '0');
    final minute = wib.minute.toString().padLeft(2, '0');
    return '${wib.day} ${months[wib.month - 1]} ${wib.year} · $hour.$minute WIB';
  }

  String fare(int amount) {
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (match) => '${match[1]}.',
    );
    return 'Rp$formatted / orang';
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
                'stops': pickup.text
                    .split(',')
                    .map((stop) => stop.trim())
                    .toList(),
                'depart': depart.toUtc().toIso8601String(),
                'seats': int.tryParse(seats.text),
                'fee': int.tryParse(fee.text),
              }, 'Perjalananmu diterbitkan.'),
        child: const Text('Terbitkan perjalanan'),
      ),
    ],
  );

  Widget distanceRow(IconData icon, String label, double? km) {
    return Row(
      children: [
        Icon(icon, size: 19, color: teal),
        const SizedBox(width: 9),
        Expanded(flex: 3, child: Text(label)),
        const SizedBox(width: 6),
        Flexible(
          flex: 2,
          child: Text(
            distanceText(km),
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700, color: teal),
          ),
        ),
      ],
    );
  }

  Widget selector({
    required String label,
    required String? value,
    required Iterable<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          isDense: true,
          hint: const Text('Pilih lokasi acuan'),
          value: value,
          items: [
            for (final name in options)
              DropdownMenuItem(
                value: name,
                child: Text(name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: busy ? null : onChanged,
        ),
      ),
    );
  }

  Widget rideCard(RideOption option, Map<String, double> distances) {
    final data = option.data;
    final id = option.id;
    final nearest = option.nearest;
    final choices = option.choices;
    final booked = data['booked'] as String?;
    final selected = stops[id];
    final stop = choices.contains(selected)
        ? selected!
        : nearest?.name ?? choices.first;
    final full = option.free == 0;
    final atDestination = option.destinationKm == 0;

    return Card(
      key: ValueKey(id),
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  format(option.depart),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: full ? const Color(0xffffeedb) : mint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    full ? 'Kursi penuh' : '${option.free} kursi tersedia',
                    style: TextStyle(
                      color: full ? const Color(0xff894712) : teal,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              "${data['origin']} → ${data['destination']}",
              style: const TextStyle(
                fontSize: 21,
                height: 1.25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              fare(data['fee']),
              style: const TextStyle(fontWeight: FontWeight.w600, color: teal),
            ),
            if (!driver && referenceName != null) ...[
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: mint,
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    distanceRow(
                      Icons.flag_outlined,
                      'Jarak ke tujuan',
                      option.destinationKm,
                    ),
                    if (atDestination)
                      const Padding(
                        padding: EdgeInsets.only(top: 4, left: 28),
                        child: Text(
                          'Lokasi acuan sama dengan tujuan.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    const Divider(height: 22, color: Color(0xffc5e3da)),
                    distanceRow(
                      Icons.location_on_outlined,
                      nearest == null
                          ? 'Titik jemput terdekat'
                          : 'Jemput terdekat · ${nearest.name}',
                      nearest?.km,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text("Pengemudi: ${data['driver_name'] ?? 'Demo'}"),
            if (driver) Text('Pilihan jemput: ${choices.join(', ')}'),
            if (booked != null) ...[
              Text(
                'Dijemput di $booked',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (!driver)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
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
                ),
            ] else if (!driver && !full) ...[
              selector(
                label: 'Titik jemput untuk pesanan',
                value: stop,
                options: choices,
                onChanged: (value) {
                  if (value != null) setState(() => stops[id] = value);
                },
              ),
              if (referenceName != null && stop != nearest?.name)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Jarak ke pilihanmu: ${distanceText(distances[placeKey(stop)])}',
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () => submit('rides/$id/book', {
                        'stop': stop,
                      }, 'Kursi dipesan.'),
                icon: const Icon(Icons.event_seat_outlined, size: 20),
                label: const Text('Pesan 1 kursi'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reference = driver ? null : pickupPoints[referenceName];
    final distances = <String, double>{
      if (reference != null)
        for (final entry in pickupPoints.entries)
          placeKey(entry.key): haversineKm(reference, entry.value),
    };
    final options = [
      for (final item in rides)
        if (item["is_driver"] == driver)
          RideOption(item as Map<String, dynamic>, distances),
    ];
    if (reference != null) options.sort(RideOption.compare);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_car_filled_rounded, color: Color(0xff87efc9)),
            SizedBox(width: 10),
            Text('NebengKampus', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Profil saya',
            onPressed: busy ? null : profile,
            icon: const Icon(Icons.account_circle_outlined),
          ),
          IconButton(
            tooltip: 'Segarkan perjalanan',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => message = '');
              refresh();
              loadPickupPoints();
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 710),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Penumpang')),
                  ButtonSegment(value: true, label: Text('Pengemudi')),
                ],
                selected: {driver},
                onSelectionChanged: busy
                    ? null
                    : (selected) {
                        setState(() {
                          driver = selected.first;
                          message = '';
                        });
                        refresh();
                      },
              ),
              if (message.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(message),
                ),
              const SizedBox(height: 20),
              Text(
                driver ? 'Tawarkan perjalanan' : 'Cari tebengan',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              if (driver) ...[
                offer(),
                const SizedBox(height: 24),
                const Text(
                  'Perjalanan saya',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ] else ...[
                if (pickupPointsFailed)
                  TextButton(
                    onPressed: loadPickupPoints,
                    child: const Text('Muat ulang lokasi acuan'),
                  ),
                if (pickupPoints.isNotEmpty)
                  selector(
                    label: 'Lokasi acuan penumpang',
                    value: referenceName,
                    options: pickupPoints.keys,
                    onChanged: (name) {
                      setState(() {
                        referenceName = name;
                        stops.clear();
                        message = '';
                      });
                    },
                  ),
                if (reference != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 9),
                    child: Text(
                      'Jarak garis lurus dari lokasi acuan · Koordinat demo',
                      style: TextStyle(fontSize: 13, color: Color(0xff48626a)),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              if (loading)
                const LinearProgressIndicator()
              else if (options.isEmpty && message.isEmpty)
                Text(
                  driver
                      ? 'Kamu belum menawarkan perjalanan.'
                      : 'Belum ada tebengan dari pengemudi lain.',
                ),
              for (final option in options) rideCard(option, distances),
            ],
          ),
        ),
      ),
    );
  }
}
