import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'package:file_selector/file_selector.dart' as picker;
import 'package:url_launcher/url_launcher.dart' as links;
part 'pickup.dart';
part 'chat.dart';
part 'design.dart';
part 'account.dart';
part 'trips.dart';
part 'verification.dart';

const ink = Color(0xff102f39);
const teal = Color(0xff006b60);
const mint = Color(0xffe7f6f0);
const border = Color(0xffd7e4e4);

void main() => runApp(
  MaterialApp(
    title: 'NebengKampus',
    builder: (context, child) {
      final media = MediaQuery.of(context);
      const preview = bool.fromEnvironment('PHONE_PREVIEW', defaultValue: true);
      if (!kIsWeb ||
          !preview ||
          media.size.width < 600 ||
          media.size.height < 500) {
        return child!;
      }
      final size = Size(390, math.min(844.0, media.size.height - 40));
      return ColoredBox(
        color: const Color(0xffdce9e7),
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: ink,
              borderRadius: BorderRadius.circular(31),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33102f39),
                  blurRadius: 32,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox.fromSize(
                size: size,
                child: MediaQuery(
                  data: media.copyWith(size: size),
                  child: child!,
                ),
              ),
            ),
          ),
        ),
      );
    },
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: teal)
          .copyWith(primary: teal, onSurface: ink, surface: Colors.white),
      scaffoldBackgroundColor: const Color(0xfff1f6f5),
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: border),
        ),
      ),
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

  final _updates = _PassengerUpdates();
  Timer? homeTimer;
  bool checking = false;
  String? alert;
  Future<void> pollStatus() async {
    if (!mounted ||
        admin ||
        driver ||
        checking ||
        busy ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    checking = true;
    final generation = loadId;
    try {
      final items = await _readTrips(authHeaders, 'passenger');
      if (!mounted ||
          driver ||
          busy ||
          generation != loadId ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final change = _updates.accept(items);
      if (change != null) {
        setState(() {
          alert = change;
          message = '';
          rides.removeWhere((r) => _updates.closed.contains(r['id']));
        });
        await refresh();
      }
    } catch (_) {
      if (mounted && !driver) {
        setState(() => syncFailed = true);
      }
      return;
    } finally {
      checking = false;
    }
    if (mounted && syncFailed) {
      setState(() => syncFailed = false);
    }
  }

  bool syncFailed = false;

  Future<void> openActivity({bool history = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripsPage(
          headers: authHeaders,
          role: driver ? 'driver' : 'passenger',
          onUpdate: driver ? null : _updates.accept,
          history: history,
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
    final exit = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 540),
      builder: (ctx) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Profil saya',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                user['name'] ?? 'Mahasiswa',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              if (!admin) Text("NIM ${user['nim'] ?? '—'}"),
              SelectableText(user['email'] ?? ''),
              const Divider(height: 32),
              Text(
                admin
                    ? 'Admin kampus'
                    : driver
                    ? 'Peran aktif · Pengemudi'
                    : 'Peran aktif · Penumpang',
                style: const TextStyle(
                  color: teal,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!admin) ...[
                const SizedBox(height: 8),
                if (!driver)
                  const Text('Untuk mengemudi, verifikasi KTM dan SIM C.'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'switch'),
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(driver ? 'Jadi penumpang' : 'Jadi pengemudi'),
                ),
              ],
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => Navigator.pop(ctx, 'logout'),
                icon: const Icon(Icons.logout),
                label: const Text('Keluar'),
              ),
            ],
          ),
        ),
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
    homeTimer = Timer.periodic(const Duration(seconds: 5), (_) => pollStatus());
  }

  @override
  void dispose() {
    homeTimer?.cancel();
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
          if (!driver) {
            for (final r in data) {
              if (r['booked'] != null) {
                _updates.watched.add(r['id'] as int);
              }
            }
          }
          loading = false;
        });
      }
    } catch (_) {
      if (mounted && requestId == loadId) {
        setState(() {
          loading = false;
          rides = [];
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
      if (response.statusCode < 300 && cancel) {
        _updates.watched.remove(int.tryParse(path.split('/')[1]));
      }
      var failure = 'Permintaan gagal. Periksa isian atau ketersediaan kursi.';
      if (response.statusCode == 409) {
        // Server conflicts carry a specific Indonesian reason, e.g. "Kursi penuh."
        try {
          final reason = jsonDecode(response.body)['message'];
          if (reason is String && reason.isNotEmpty) {
            failure = reason;
          }
        } catch (_) {
          // Keep the generic message when the body is not JSON.
        }
      }
      setState(() {
        message = response.statusCode < 300
            ? success
            : response.statusCode == 403
            ? 'Buka ikon perisai untuk verifikasi KTM (penumpang) atau KTM dan SIM C (pengemudi).'
            : failure;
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

  String previousOrigin = 'Royal Plaza';

  void routeChanged(TextEditingController fieldController) {
    if (fieldController == origin) {
      if (placeKey(pickup.text) == placeKey(previousOrigin)) {
        pickup.text = origin.text;
      }
      previousOrigin = origin.text;
    }
    road.clear();
    customFee = false;
    fee.clear();
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: controller,
      onChanged: (_) => setState(() {
        if (controller == origin || controller == destination) {
          routeChanged(controller);
        }
      }),
      enabled: !busy,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        suffixIcon:
            (controller == origin || controller == destination) &&
                pickupPoints.isNotEmpty
            ? PopupMenuButton<String>(
                tooltip: 'Pilih lokasi',
                enabled: !busy,
                icon: const Icon(Icons.arrow_drop_down),
                itemBuilder: (_) => [
                  for (final name in pickupPoints.keys)
                    PopupMenuItem(value: name, child: Text(name)),
                ],
                onSelected: (name) {
                  if (controller.text == name) return;
                  setState(() {
                    controller.text = name;
                    routeChanged(controller);
                  });
                },
              )
            : null,
      ),
    ),
  );

  bool flexible = false;

  Future<void> coordination([int? rideId]) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _PickupHub(headers: authHeaders, rideId: rideId),
      ),
    );
    if (mounted) {
      await refresh();
    }
  }

  Widget offer() {
    final samePlace =
        origin.text.trim().isNotEmpty &&
        placeKey(origin.text) == placeKey(destination.text);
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
    final meters = km != null && km <= 100 ? (km * 1000).round() : 0;
    final suggestion = studentFare(meters);
    final limit = suggestion == null
        ? 0
        : math.min(100000, suggestion * 12 ~/ 10);
    final amount = customFee ? int.tryParse(fee.text.trim()) : suggestion;
    final validAmount =
        suggestion != null && amount != null && amount >= 0 && amount <= limit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Icon(Icons.two_wheeler, color: teal),
            Text('Motor  ·  1 penumpang  ·  Iuran berdasarkan jarak'),
          ],
        ),
        const SizedBox(height: 12),
        field('Berangkat dari', origin),
        if (samePlace)
          Text(
            'Pilih tujuan yang berbeda dari lokasi keberangkatan.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        field('Tujuan', destination),
        field('Titik jemput (pisahkan koma)', pickup),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Terima pengajuan jemput searah'),
          subtitle: const Text(
            'Periksa lokasi di menu Jemput sebelum menyetujui.',
          ),
          value: flexible,
          onChanged: busy ? null : (v) => setState(() => flexible = v),
        ),
        const SizedBox(height: 12),
        Text(
          'Estimasi iuran perjalanan',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: const Text('Pengaturan BBM'),
          subtitle: Text(
            "${efficiency.text} km/liter  ·  Rp${price.text}/liter",
          ),
          children: [
            const Text(
              'Sesuaikan angka contoh dengan konsumsi motor dan harga BBM.',
            ),
            field('Konsumsi BBM (km/liter)', efficiency, number: true),
            field('Harga per liter (Rp)', price, number: true),
          ],
        ),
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
              if (suggestion == null || km == null)
                const Text(
                  'Isi jarak jalan jika lokasi belum dikenal. Rentang 0,001–100 km.',
                )
              else ...[
                Text(
                  "${manual ? 'Jarak jalan' : 'Jarak garis lurus'} · $meters m",
                ),
                if (!manual)
                  const Text(
                    'Isi jarak jalan untuk mengikuti rute sebenarnya.',
                  ),
                if (total != null && total.isFinite)
                  Text('Estimasi BBM motor · ${rupiah(total.round())}')
                else
                  const Text('Periksa konsumsi dan harga BBM.'),
                const SizedBox(height: 8),
                Text(
                  'Rekomendasi · ${rupiah(suggestion)}',
                  style: const TextStyle(
                    color: teal,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Batas iuran manual ${rupiah(limit)} · gratis diperbolehkan',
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
        if (customFee) field('Iuran per orang (Rp)', fee, number: true),
        if (customFee && !validAmount)
          const Text('Periksa jarak dan batas iuran.'),
        TextButton(
          onPressed: pickTime,
          child: Text('Keberangkatan · ${format(depart)}'),
        ),
        FilledButton(
          onPressed: busy || samePlace || !validAmount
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
                  'flexible': flexible,
                  'fare_m': meters,
                  'by_road': manual,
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
    final mine = !driver && booked != null;
    final unavailable = full && !mine;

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
                    color: unavailable ? const Color(0xffffeedb) : mint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    mine
                        ? 'Dipesan'
                        : full
                        ? 'Penuh'
                        : '${option.free} kursi',
                    style: TextStyle(
                      color: unavailable ? const Color(0xff894712) : teal,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _journey(data['origin'], data['destination']),
            const Divider(height: 26),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!driver)
                  Text("Pengemudi · ${data['driver_name'] ?? 'Demo'}")
                else
                  const Text('Iuran'),
                Text(
                  data['fee'] == 0 ? 'Gratis' : rupiah(data['fee']),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: teal,
                  ),
                ),
              ],
            ),
            if (!driver && referenceName != null && !mine && !full)
              ExpansionTile(
                key: ValueKey('distance-$id-$referenceName'),
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                childrenPadding: const EdgeInsets.only(bottom: 12),
                title: Text(
                  nearest == null
                      ? 'Lihat jarak'
                      : 'Jemput terdekat · ${distanceText(nearest.km)}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: teal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                children: [
                  if (nearest != null)
                    distanceRow(Icons.place_outlined, nearest.name, nearest.km),
                  const SizedBox(height: 8),
                  distanceRow(
                    Icons.flag_outlined,
                    'Ke tujuan',
                    option.destinationKm,
                  ),
                ],
              ),
            const SizedBox(height: 10),
            if (driver) Text('Pilihan jemput: ${choices.join(', ')}'),
            if (booked != null) ...[
              Text(
                'Dijemput di $booked',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (mine) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: busy ? null : () => coordination(),
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Buka penjemputan'),
                ),
              ],
              if (!driver)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Batalkan pesanan?'),
                                content: const Text(
                                  'Kursi dilepas dan percakapan pesanan ini ikut terhapus. Tindakan ini tidak bisa diurungkan.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Kembali'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Batalkan pesanan'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true && mounted) {
                              await submit(
                                'rides/$id/book',
                                {},
                                'Pesanan dibatalkan.',
                                cancel: true,
                              );
                            }
                          },
                    child: const Text('Batalkan pesanan'),
                  ),
                ),
            ] else if (!driver && !full) ...[
              if (choices.length == 1)
                Text(
                  'Jemput di $stop',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                )
              else
                selector(
                  label: 'Titik jemput',
                  value: stop,
                  options: choices,
                  onChanged: (value) {
                    if (value != null) setState(() => stops[id] = value);
                  },
                ),
              if (referenceName != null &&
                  stop != nearest?.name &&
                  distances.containsKey(placeKey(stop)))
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
              if (data['flexible'] == 1 || data['flexible'] == true)
                TextButton.icon(
                  onPressed: busy ? null : () => coordination(id),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Ajukan lokasi lain'),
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
            tooltip: 'Penjemputan dan chat',
            onPressed: busy ? null : () => coordination(),
            icon: const Icon(Icons.forum_outlined),
          ),
          IconButton(
            tooltip: 'Segarkan perjalanan',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => message = '');
              refresh();
              pollStatus();
              loadPickupPoints();
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: math.max(68.0, 52.0 + MediaQuery.textScalerOf(context).scale(12)),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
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
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          driver ? 'Pengemudi' : 'Penumpang',
                          style: const TextStyle(
                            color: teal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          driver ? 'Tawarkan perjalanan' : 'Cari tebengan',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: ink,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Ubah peran',
                    onPressed: busy ? null : profile,
                    icon: const Icon(Icons.swap_horiz_rounded),
                  ),
                ],
              ),
              if (!driver && syncFailed)
                const Text('Pembaruan status tertunda. Periksa koneksi.'),
              if (!driver && alert != null)
                Card(
                  color: mint,
                  child: ListTile(
                    leading: const Icon(
                      Icons.notifications_active_outlined,
                      color: teal,
                    ),
                    title: Text(alert!),
                    subtitle: const Text('Ketuk untuk melihat riwayat'),
                    trailing: IconButton(
                      tooltip: 'Tutup',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => alert = null),
                    ),
                    onTap: () {
                      setState(() => alert = null);
                      openActivity(history: true);
                    },
                  ),
                ),
              if (message.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: border),
                    ),
                    child: Text(message),
                  ),
                ),
              const SizedBox(height: 16),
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
                    label: 'Lokasi acuan',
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
                      'Jarak garis lurus dari lokasi acuan',
                      style: TextStyle(fontSize: 13, color: Color(0xff48626a)),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              if (loading)
                const LinearProgressIndicator()
              else if (options.isEmpty && message.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(Icons.route_outlined, size: 34, color: teal),
                        const SizedBox(height: 12),
                        Text(
                          driver
                              ? 'Belum ada perjalanan mendatang'
                              : 'Belum ada tebengan tersedia',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          driver
                              ? 'Isi formulir di atas untuk menawarkan tebengan.'
                              : 'Cek lagi nanti atau segarkan daftar perjalanan.',
                          textAlign: TextAlign.center,
                        ),
                        if (!driver)
                          TextButton.icon(
                            onPressed: refresh,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Segarkan daftar'),
                          ),
                      ],
                    ),
                  ),
                ),
              for (final option in options) rideCard(option, distances),
            ],
          ),
        ),
      ),
    );
  }
}
