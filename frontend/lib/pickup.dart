part of 'main.dart';

int? studentFare(int meters) {
  if (meters < 1 || meters > 100000) {
    return null;
  }
  if (meters <= 1000) {
    return 3000;
  }
  if (meters <= 2000) {
    return 4000;
  }
  if (meters <= 3000) {
    return 5000;
  }
  if (meters <= 5000) {
    return 6000;
  }
  if (meters <= 7000) {
    return 7000;
  }
  return ((meters + 999) ~/ 1000) * 1000;
}

Uri driverPickupMap(Map row) {
  final link = (row['link'] as String?)?.trim() ?? '';
  final uri = Uri.tryParse(link);
  if (uri != null &&
      uri.scheme == 'https' &&
      const {
        'maps.app.goo.gl',
        'goo.gl',
        'google.com',
        'www.google.com',
        'maps.google.com',
      }.contains(uri.host)) {
    return uri;
  }
  final stop = (row['stop'] ?? '').toString().trim();
  final place = stop.isEmpty ? row['origin'].toString() : stop;
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': place.toLowerCase().contains('surabaya')
        ? place
        : '$place, Surabaya',
  });
}

class _PickupHub extends StatefulWidget {
  const _PickupHub({required this.headers, this.rideId});
  final Map<String, String> headers;
  final int? rideId;
  @override
  State<_PickupHub> createState() => _PickupHubState();
}

class _PickupHubState extends State<_PickupHub> {
  final phone = TextEditingController();
  final stop = TextEditingController();
  final link = TextEditingController();
  Map? data;
  bool saving = false;
  bool sent = false;
  String error = '';
  Timer? timer;
  int version = 0;
  int? loading;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (loading == null &&
          !saving &&
          ModalRoute.of(context)?.isCurrent == true) {
        load();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    phone.dispose();
    stop.dispose();
    link.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final ticket = ++version;
    loading = ticket;
    try {
      final res = await http
          .get(accountApi('coordination'), headers: widget.headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        throw Exception();
      }
      final result = jsonDecode(res.body) as Map;
      if (!mounted || ticket != version) {
        return;
      }
      setState(() {
        if (!result.containsKey('has_phone')) {
          throw const FormatException('Versi API belum sesuai');
        }
        data = result;
        error = '';
      });
    } catch (_) {
      if (mounted && ticket == version) {
        setState(() {
          data = null;
          error = 'Gagal memuat data. Segarkan atau masuk kembali.';
        });
      }
    } finally {
      if (loading == ticket) {
        loading = null;
      }
    }
  }

  void notice(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> send(String path, Map body) async {
    if (saving) {
      return;
    }
    version++;
    setState(() => saving = true);
    try {
      final res = await http
          .post(
            accountApi(path.startsWith('trips/') ? path : 'coordination/$path'),
            headers: {...widget.headers, 'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) {
        return;
      }
      if (res.statusCode == 204) {
        if (path == 'phone') {
          phone.clear();
        }
        if (path.endsWith('/ask')) {
          sent = true;
        }
        notice(
          path == 'phone'
              ? 'Kontak diperbarui.'
              : path.endsWith('/ask')
              ? 'Terkirim. Tunggu persetujuan pengemudi.'
              : path.endsWith('/finish')
              ? 'Perjalanan selesai. Lihat Aktivitas → Riwayat.'
              : 'Status diperbarui.',
        );
      } else {
        notice(
          res.statusCode == 422 && path.endsWith('/ask')
              ? 'Isi nama titik dan tautan dari Bagikan di Google Maps.'
              : (jsonDecode(res.body)['message'] ?? 'Permintaan gagal.')
                    .toString(),
        );
      }
    } catch (_) {
      notice('Periksa status sebelum mencoba lagi.');
    } finally {
      if (mounted) {
        await load();
        if (mounted) {
          setState(() => saving = false);
        }
      }
    }
  }

  Future<void> open(Uri uri) async {
    try {
      if (await links.launchUrl(
        uri,
        mode: links.LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // The device may have no application for this URL.
    }
    notice('Tautan tidak dapat dibuka. Periksa browser atau aplikasi.');
  }

  Future<void> finishRide(Map row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Selesaikan perjalanan?'),
        content: Text(
          "Pastikan sudah tiba di ${row['destination']}. Perjalanan akan masuk ke riwayat kedua pihak.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Selesaikan'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await send("trips/${row['ride_id']}/finish", {});
    }
  }

  Future<void> deletePhone() async {
    final agree = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus nomor WhatsApp?'),
        content: const Text('Berbagi nomor akan berhenti di semua pesanan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (mounted && agree == true) {
      await send('phone', {'phone': ''});
    }
  }

  Widget entry(Map row, bool driver, bool confirmed) {
    final pending = row['status'] == 'pending';
    final rid = row['ride_id'];
    final dt = DateTime.parse("${row['depart']}Z")
        .toUtc()
        .add(const Duration(hours: 7));
    final when =
        "${dt.day}/${dt.month} · ${dt.hour.toString().padLeft(2, '0')}.${dt.minute.toString().padLeft(2, '0')}";
    final other = row['phone'];
    final amount = row['fee'].toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]}.',
    );
    final due =
        confirmed &&
        (row['due'] as bool? ??
            !DateTime.parse("${row['depart']}Z")
                .isAfter(DateTime.now().toUtc()));
    final status = confirmed
        ? (due ? 'Menunggu penyelesaian' : 'Dikonfirmasi')
        : pending
        ? (driver ? 'Perlu persetujuan' : 'Menunggu persetujuan')
        : 'Pengajuan tidak diterima';
    Widget action(String code, String title) => OutlinedButton(
      onPressed: saving
          ? null
          : () => send('$rid/$code', {'request_id': row['id']}),
      child: Text(title),
    );
    return Card(
      key: ValueKey('$rid-${row['booking_id'] ?? row['id']}-$confirmed'),
      margin: const EdgeInsets.only(bottom: 14),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: confirmed ? mint : const Color(0xfffff1d9),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: confirmed ? teal : const Color(0xff774614),
                    ),
                  ),
                ),
                Text(
                  '$when WIB',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _journey(row['origin'], row['destination']),
            const Divider(height: 26),
            if (confirmed || driver)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    "${driver ? 'Penumpang' : 'Pengemudi'} · ${row['name']}",
                  ),
                  Text(
                    amount == '0' ? 'Gratis' : 'Rp$amount',
                    style: const TextStyle(
                      color: teal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 6),
            Text("Jemput di ${row['stop']}"),
            const SizedBox(height: 8),
            if (driver && (confirmed || pending))
              OutlinedButton.icon(
                onPressed: () => open(driverPickupMap(row)),
                icon: const Icon(Icons.place_outlined),
                label: const Text('Buka Google Maps'),
              ),
            if (!confirmed && pending)
              Wrap(
                spacing: 8,
                children: [
                  if (driver) ...[
                    action('accept', 'Terima'),
                    action('reject', 'Tolak'),
                  ] else
                    action('withdraw', 'Tarik pengajuan'),
                ],
              ),
            if (due)
              Text(
                driver
                    ? 'Selesaikan setelah tiba di tujuan.'
                    : 'Menunggu pengemudi menyelesaikan perjalanan.',
              ),
            if (confirmed && data?['has_phone'] == true)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bagikan WhatsApp saya'),
                subtitle: Text("Hanya dengan ${row['name']} untuk pesanan ini"),
                value: row['sharing'] == true,
                onChanged: saving
                    ? null
                    : (value) => send('$rid/share', {
                        'booking_id': row['booking_id'],
                        'share': value,
                      }),
              ),
            if (confirmed && other == null)
              const Text('Rekan belum membagikan WhatsApp.'),
            if (confirmed && other != null)
              FilledButton.icon(
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Buka WhatsApp'),
                onPressed: () {
                  final text =
                      "Halo ${row['name']}, saya ${driver ? 'pengemudi' : 'penumpang'} NebengKampus menuju ${row['destination']} ($when). Kita bertemu di ${row['stop']}, ya?";
                  open(Uri.https('wa.me', '/$other', {'text': text}));
                },
              ),
            if (driver && due)
              FilledButton.icon(
                onPressed: saving ? null : () => finishRide(row),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Selesaikan perjalanan'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = data?['driver'] == true;
    final requests = data?['requests'] as List? ?? [];
    final rides = data?['rides'] as List? ?? [];
    final id = widget.rideId;
    final showForm =
        id != null &&
        !driver &&
        !sent &&
        !requests.any((r) => r['ride_id'] == id) &&
        !rides.any((r) => r['ride_id'] == id);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Penjemputan'),
        actions: [
          const Center(
            child: Text(
              String.fromEnvironment('NK_VERSION', defaultValue: 'lokal'),
              style: TextStyle(fontSize: 11),
            ),
          ),
          IconButton(
            onPressed: saving ? null : load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Segarkan',
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (saving || (data == null && error.isEmpty))
                const LinearProgressIndicator(),
              if (error.isNotEmpty) Text(error),
              if (data != null) ...[
                if (showForm) ...[
                  Text(
                    'Lokasi jemput lain',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Text(
                    'Pilih tempat umum yang searah. Kursi dipesan setelah pengemudi menyetujui.',
                  ),
                  TextField(
                    controller: stop,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Nama tempat dan patokan',
                    ),
                  ),
                  TextField(
                    controller: link,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Tautan Google Maps',
                      hintText: 'Bagikan → Salin link',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () => send('$id/ask', {
                            'stop': stop.text.trim(),
                            'link': link.text.trim(),
                          }),
                    child: const Text('Ajukan penjemputan'),
                  ),
                ],
                if (!showForm) ...[
                  for (final r in requests)
                    if (r['status'] == 'pending') entry(r, driver, false),
                  for (final r in rides) entry(r, driver, true),
                  for (final r in requests)
                    if (r['status'] != 'pending') entry(r, driver, false),
                  if (requests.isEmpty && rides.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Column(
                        children: [
                          const Icon(Icons.two_wheeler, size: 38, color: teal),
                          const SizedBox(height: 12),
                          Text(
                            driver
                                ? 'Belum ada penumpang'
                                : 'Belum ada penjemputan',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Kembali ke beranda'),
                          ),
                        ],
                      ),
                    ),
                  ExpansionTile(
                    key: const ValueKey('phone-settings'),
                    leading: const Icon(Icons.phone_outlined, color: teal),
                    tilePadding: EdgeInsets.zero,
                    title: const Text('WhatsApp saya'),
                    subtitle: Text(
                      data!['has_phone'] != true
                          ? 'Opsional · belum disimpan'
                          : 'Nomor tersimpan',
                    ),
                    children: [
                      const Text(
                        'Simpan lalu aktifkan berbagi di pesanan yang kamu pilih. Mengganti atau menghapus nomor mencabut semua izin. Rekan bisa menyimpan nomor yang sudah dilihat. Mengirim pesan lewat WhatsApp juga memperlihatkan nomormu.',
                      ),
                      TextField(
                        controller: phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Nomor Indonesia',
                          hintText: '08… atau +628…',
                        ),
                      ),
                      OutlinedButton(
                        onPressed: saving
                            ? null
                            : () {
                                if (phone.text.trim().isEmpty) {
                                  notice('Isi nomor WhatsApp dahulu.');
                                  return;
                                }
                                send('phone', {'phone': phone.text.trim()});
                              },
                        child: const Text('Simpan kontak'),
                      ),
                      if (data!['has_phone'] == true)
                        TextButton.icon(
                          onPressed: saving ? null : deletePhone,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Hapus nomor WhatsApp'),
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
