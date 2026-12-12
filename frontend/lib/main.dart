import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:file_selector/file_selector.dart' as picker;
part 'account.dart';
part 'trips.dart';
part 'verification.dart';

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
  bool get admin =>
      const [true, 1, '1'].contains(widget.session['user']?['is_admin']);
  Future<void> changeRole() async {
    if (busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final r = await http
          .post(
            api('active-role'),
            headers: authHeaders,
            body: {'role': driver ? 'passenger' : 'driver'},
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) {
        return;
      }
      if (r.statusCode == 401) {
        widget.onExit();
        return;
      }
      final data = jsonDecode(utf8.decode(r.bodyBytes));
      setState(() {
        if (r.statusCode == 200) {
          driver = data['role'] == 'driver';
          referenceName = null;
          stops.clear();
          message = driver ? 'Mode pengemudi aktif.' : 'Mode penumpang aktif.';
        } else {
          message = r.statusCode == 403
              ? 'Buka Verifikasi untuk mendapatkan persetujuan KTM dan SIM C.'
              : data['message'] ?? 'Gagal mengganti peran.';
        }
      });
      await refresh();
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Periksa koneksi lalu segarkan beranda.');
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> openActivity() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripsPage(
          headers: authHeaders,
          role: driver ? 'driver' : 'passenger',
          date: format,
          money: rupiah,
        ),
      ),
    );
    if (mounted) {
      await refresh();
    }
  }

  Future<void> profile() async {
    final user = widget.session['user'];
    final exit = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profil saya'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user['name'] ?? 'Mahasiswa',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (!admin) Text("NIM ${user['nim'] ?? '—'}"),
              Text(user['email'] ?? ''),
              if (!admin) ...[
                const Divider(height: 28),
                Text(
                  driver
                      ? 'Peran aktif · Pengemudi'
                      : 'Peran aktif · Penumpang',
                  style: const TextStyle(
                    color: teal,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Selesaikan perjalanan dan pesanan aktif sebelum berganti peran.',
                ),
                if (!driver)
                  const Text('Pengemudi perlu persetujuan KTM dan SIM C.'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'switch'),
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(driver ? 'Jadi penumpang' : 'Jadi pengemudi'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'logout'),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (!mounted || exit == null) {
      return;
    }
    if (exit == 'switch') {
      await changeRole();
      return;
    }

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
  final fee = TextEditingController();
  final efficiency = TextEditingController(text: '40');
  final price = TextEditingController(text: '10000');
  final road = TextEditingController();
  bool customFee = false;
  DateTime depart = DateTime.now().add(const Duration(days: 1));

  Uri api(String path) => accountApi(path);
  @override
  void initState() {
    super.initState();
    driver = widget.session['user']?['active_role'] == 'driver';
    if (admin) {
      return;
    }
    refresh();
    loadPickupPoints();
  }

  @override
  void dispose() {
    for (final controller in [
      origin,
      destination,
      pickup,
      fee,
      efficiency,
      price,
      road,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> refresh() async {
    final requestId = ++loadId;
    try {
      final me = await http
          .get(api('me'), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      if (!mounted || requestId != loadId) {
        return;
      }
      if (me.statusCode == 401) {
        widget.onExit();
        return;
      }
      if (me.statusCode != 200) {
        throw Exception();
      }
      final current = jsonDecode(me.body)['user']['active_role'];
      setState(() => driver = current == 'driver');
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
            : response.statusCode == 403
            ? 'Buka ikon perisai untuk verifikasi KTM (penumpang) atau KTM dan SIM C (pengemudi).'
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

  String rupiah(int amount) {
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (match) => '${match[1]}.',
    );
    return 'Rp$formatted';
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      enabled: !busy,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget offer() {
    final points = {
      for (final e in pickupPoints.entries) placeKey(e.key): e.value,
    };
    final start = points[placeKey(origin.text)];
    final end = points[placeKey(destination.text)];
    double? positive(String input) {
      final value = double.tryParse(input.trim().replaceAll(',', '.'));
      return value != null && value.isFinite && value > 0 ? value : null;
    }

    final manual = road.text.trim().isNotEmpty;
    final km = manual
        ? positive(road.text)
        : start != null && end != null
        ? haversineKm(start, end)
        : null;
    final rate = positive(efficiency.text);
    final fuel = int.tryParse(price.text.trim());
    final total =
        km != null && km > 0 && rate != null && fuel != null && fuel > 0
        ? km / rate * fuel
        : null;
    final share = total != null && total.isFinite ? total / 2 : null;
    final suggestion = share != null && share <= 100000.49
        ? share.round()
        : null;
    final amount = customFee ? int.tryParse(fee.text.trim()) : suggestion;
    final validAmount = amount != null && amount >= 0 && amount <= 100000;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.two_wheeler, color: teal),
          title: Text('Motor · 1 kursi penumpang'),
          subtitle: Text('Biaya BBM dibagi dua dengan pengemudi.'),
        ),
        field('Berangkat dari', origin),
        field('Tujuan', destination),
        field('Titik jemput (pisahkan dengan koma)', pickup),
        const SizedBox(height: 12),
        Text(
          'Estimasi iuran BBM',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text(
          'Sesuaikan angka contoh dengan kendaraan dan harga BBM yang kamu pakai.',
        ),
        field('Konsumsi BBM (km/liter)', efficiency, number: true),
        field('Harga per liter (Rp)', price, number: true),
        field('Jarak jalan (km, opsional)', road, number: true),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: mint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (km == null || km <= 0)
                Text(
                  manual ? 'Masukkan jarak jalan lebih dari 0 km.' : 'Jarak belum tersedia. Isi jarak jalan atau tentukan iuran sendiri.',
                )
              else ...[
                Text(
                  "${manual ? 'Jarak jalan' : 'Jarak garis lurus'} · ${distanceText(km)}",
                ),
                if (!manual) const Text('Rute jalan bisa lebih panjang.'),
                if (rate == null || fuel == null || fuel <= 0)
                  const Text(
                    'Isi konsumsi positif dan harga dalam rupiah bulat positif.',
                  )
                else if (suggestion != null && total != null) ...[
                  Text('Biaya BBM · ${rupiah(total.round())}'),
                  const Text('Bagian penumpang · ½ biaya BBM'),
                  const SizedBox(height: 6),
                  Text(
                    '${rupiah(suggestion)} / orang',
                    style: const TextStyle(
                      color: teal,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ] else
                  const Text(
                    'Periksa angka yang diisi. Batas iuran Rp100.000 per orang.',
                  ),
              ],
            ],
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tentukan iuran sendiri'),
          value: customFee,
          onChanged: busy
              ? null
              : (v) => setState(() {
                  customFee = v;
                  if (v) {
                    fee.text = suggestion?.toString() ?? '';
                  }
                }),
        ),
        if (customFee)
          field('Iuran per orang (Rp0–100.000)', fee, number: true),
        if (customFee && !validAmount)
          const Text('Gunakan angka bulat dari 0 sampai 100000.'),
        TextButton(
          onPressed: pickTime,
          child: Text('Keberangkatan · ${format(depart)}'),
        ),
        FilledButton(
          onPressed: busy || !validAmount
              ? null
              : () => submit('rides', {
                  'origin': origin.text.trim(),
                  'destination': destination.text.trim(),
                  'stops': pickup.text
                      .split(',')
                      .map((stop) => stop.trim())
                      .toList(),
                  'depart': depart.toUtc().toIso8601String(),
                  'seats': 1,
                  'fee': amount,
                  'vehicle': 'Motor',
                }, 'Perjalananmu diterbitkan.'),
          child: const Text('Terbitkan perjalanan'),
        ),
      ],
    );
  }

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
              "${rupiah(data['fee'])} / orang",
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
            const SizedBox(height: 8),
            if (data['vehicle'] != null)
              Text(
                data['vehicle'] as String,
                style: const TextStyle(
                  color: teal,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
              const SizedBox(height: 20),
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
    if (admin) {
      return VerificationPage(
        headers: authHeaders,
        onProfile: profile,
        notice: message,
        onMonitor: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TripsPage(
              headers: authHeaders,
              date: format,
              money: rupiah,
              role: 'admin',
            ),
          ),
        ),
      );
    }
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
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.two_wheeler, color: Color(0xff87efc9)),
              SizedBox(width: 10),
              Text(
                'NebengKampus',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        actions: [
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
      bottomNavigationBar: NavigationBar(
        height: 72,
        indicatorColor: mint,
        backgroundColor: Colors.white,
        onDestinationSelected: (index) async {
          if (busy) {
            return;
          }
          if (index == 0) {
            await refresh();
          }
          if (index == 1) {
            await openActivity();
          }
          if (index == 2 && context.mounted) {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => VerificationPage(headers: authHeaders),
              ),
            );
          }
          if (index == 3) {
            await profile();
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: teal),
            label: 'Beranda',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'Aktivitas'),
          NavigationDestination(
            icon: Icon(Icons.verified_user_outlined),
            label: 'Verifikasi',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profil',
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 710),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [ink, teal]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'UNESA  /  KETINTANG',
                            style: TextStyle(
                              letterSpacing: 1.5,
                              color: Color(0xff9fe9d6),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            "Halo, ${widget.session['user']['name'] ?? 'Mahasiswa'}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            driver ? 'Pengemudi' : 'Penumpang',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Ubah peran',
                      onPressed: busy ? null : profile,
                      icon: Icon(
                        driver
                            ? Icons.two_wheeler
                            : Icons.person_pin_circle_outlined,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ],
                ),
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
