part of 'main.dart';

Future<List<dynamic>> _readTrips(
  Map<String, String> headers,
  String role,
) async {
  final uri = accountApi('trips').replace(
    queryParameters: {
      'role': role,
      't': DateTime.now().millisecondsSinceEpoch.toString(),
    },
  );
  final response = await http
      .get(uri, headers: headers)
      .timeout(const Duration(seconds: 12));
  if (response.statusCode != 200) {
    throw Exception();
  }
  return jsonDecode(utf8.decode(response.bodyBytes)) as List;
}

class _PassengerUpdates {
  final watched = <int>{};
  final closed = <int>{};
  String? accept(List<dynamic> items) {
    final activeIds = <int>{
      for (final r in items)
        if (r['active'] == true && r['own'] == false) r['id'] as int,
    };
    final notices = <String>[];
    for (final r in items) {
      final id = r['id'] as int;
      if (!watched.contains(id) ||
          activeIds.contains(id) ||
          r['active'] == true ||
          r['own'] == true) {
        continue;
      }
      final status = r['status'];
      if (status != 'Selesai' && status != 'Dibatalkan pengemudi') {
        continue;
      }
      closed.add(id);
      notices.add(
        status == 'Selesai'
            ? "Pengemudi menyelesaikan perjalanan #$id · ${r['route']}."
            : "Pengemudi membatalkan perjalanan #$id · ${r['route']}.",
      );
    }
    watched
      ..clear()
      ..addAll(activeIds);
    return notices.isEmpty ? null : notices.join('\n');
  }
}

class TripsPage extends StatefulWidget {
  final Map<String, String> headers;
  final String role;
  final String? Function(List<dynamic>)? onUpdate;
  final bool history;
  final String Function(DateTime) date;
  final String Function(int) money;
  const TripsPage({
    super.key,
    required this.headers,
    required this.date,
    required this.money,
    required this.role,
    this.onUpdate,
    this.history = false,
  });
  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage> {
  String get role => widget.role;
  bool get admin => role == "admin";
  bool active = true, working = false;
  List<dynamic> rows = [];
  String error = '';
  @override
  void initState() {
    super.initState();
    active = !widget.history;
    load();
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted &&
          !working &&
          !polling &&
          ModalRoute.of(context)?.isCurrent == true) {
        load(null, null, true);
      }
    });
  }

  Timer? timer;
  bool polling = false;
  int revision = 0;
  String? notice;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load([Map? row, String? action, bool silent = false]) async {
    if (working) {
      return;
    }
    final version = ++revision;
    if (silent) {
      polling = true;
    } else {
      setState(() {
        working = true;
        error = '';
      });
    }
    try {
      if (row != null && !admin) {
        final id = row['id'];
        final response =
            await (row['own'] == true
                    ? http.post(
                        accountApi('trips/$id/$action'),
                        headers: widget.headers,
                      )
                    : http.delete(
                        accountApi('rides/$id/book'),
                        headers: widget.headers,
                      ))
                .timeout(const Duration(seconds: 15));
        if (response.statusCode != 204) {
          error = 'Perubahan gagal. Periksa jadwal dan status terbaru.';
        }
      }
      final data = await _readTrips(widget.headers, role);
      if (!mounted || version != revision) {
        return;
      }
      if (silent && error.startsWith('Status belum')) {
        error = '';
      }
      if (role == 'passenger') {
        final change = widget.onUpdate?.call(data);
        if (change != null) {
          notice = change;
        }
      }
      rows = data;
    } catch (_) {
      if (version == revision) {
        rows = [];
        error = 'Status belum diperbarui. Periksa koneksi atau buka kembali Aktivitas.';
      }
    } finally {
      if (silent) {
        polling = false;
      }
      if (mounted && version == revision) {
        setState(() => working = false);
      }
    }
  }

  Future<void> confirm(Map row, String action, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$label?'),
        content: Text(
          "${row['route']}\n${widget.date(DateTime.parse(row['depart']))}\n\nTindakan ini tidak bisa diurungkan.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await load(row, action);
    }
  }

  Future<void> hideHistory(List<dynamic> items, {bool all = false}) async {
    if (working || admin || active || items.isEmpty) {
      return;
    }
    final entries = items.map((e) => e['entry']).toList();
    final label = role == 'driver' ? 'pengemudi' : 'penumpang';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(all ? 'Bersihkan riwayat $label?' : 'Hapus dari riwayat?'),
        content: Text(
          "${all ? '${entries.length} catatan' : items.first['route']}\n\nHanya hilang dari riwayatmu sebagai $label. Catatan pihak lain dan admin tetap tersedia. Tindakan ini tidak dapat dibatalkan.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xffad303e),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(all ? 'Hapus semua' : 'Hapus'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || working) {
      return;
    }
    revision++;
    setState(() {
      working = true;
      error = '';
    });
    try {
      final response = await http
          .post(
            accountApi('trips/hide?role=$role'),
            headers: {...widget.headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'entries': entries}),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) {
        return;
      }
      if (response.statusCode == 204) {
        rows.removeWhere((row) => entries.contains(row['entry']));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Riwayat dihapus dari akunmu.')),
        );
      } else {
        error = 'Tidak dapat menghapus. Segarkan daftar dan coba lagi.';
      }
    } catch (_) {
      error = 'Koneksi terputus. Segarkan untuk melihat hasilnya.';
    } finally {
      if (mounted) {
        setState(() => working = false);
      }
    }
  }

  Widget card(Map row) {
    final own = row['own'] == true;
    final future = row['future'] == true;
    final cancel = own ? 'Batalkan perjalanan' : 'Batalkan pesanan';
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge(row['status']),
            const SizedBox(height: 10),
            Text(row['route'], style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(widget.date(DateTime.parse(row['depart']))),
            if (admin || !own) Text("Pengemudi · ${row['driver']}"),
            if (active && row['detail'] != '') Text(row['detail']),
            if (active && !admin && own && row['stop'] != null)
              TextButton.icon(
                icon: const Icon(Icons.place_outlined),
                label: const Text('Buka Google Maps'),
                onPressed: () async {
                  try {
                    if (await links.launchUrl(
                      _driverPickupMap(row),
                      mode: links.LaunchMode.externalApplication,
                    )) {
                      return;
                    }
                  } catch (_) {
                    // Show the same message when the device has no map handler.
                  }
                  if (mounted) {
                    setState(() => error = 'Google Maps gagal dibuka.');
                  }
                },
              ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              title: const Text('Detail perjalanan'),
              expandedAlignment: Alignment.centerLeft,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText("ID perjalanan #${row['id']}"),
                      Text("Iuran · ${widget.money(row['fee'])}"),
                      if (!active && row['detail'] != '') Text(row['detail']),
                      if ((own || admin) && row['detail'] == '')
                        const Text('Belum ada pesanan'),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ],
            ),
            if (!active) ...[
              const Divider(height: 22),
              if (row['event'] != null)
                Text(
                  "${row['status'] == 'Selesai' ? 'Selesai' : 'Dibatalkan'} · ${widget.date(DateTime.parse(row['event']))}",
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: teal,
                  ),
                )
              else
                const Text(
                  'Waktu penutupan belum tercatat',
                  style: TextStyle(fontSize: 12),
                ),
              if (!admin)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: working ? null : () => hideHistory([row]),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Hapus dari riwayat'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xffad303e),
                    ),
                  ),
                ),
            ],
            if (active && !admin)
              Wrap(
                spacing: 8,
                children: [
                  if (own && !future)
                    FilledButton(
                      onPressed: working
                          ? null
                          : () =>
                                confirm(row, 'finish', 'Selesaikan perjalanan'),
                      child: const Text('Selesaikan perjalanan'),
                    ),
                  if (own || future)
                    TextButton(
                      onPressed: working
                          ? null
                          : () => confirm(row, 'cancel', cancel),
                      child: Text(
                        cancel,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = rows
        .where(
          (r) =>
              r['active'] == active &&
              (admin || r['own'] == (role == 'driver')),
        )
        .toList();
    if (active) {
      items.sort((a, b) => (a['depart'] as String).compareTo(b['depart']));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          admin
              ? 'Pantau perjalanan'
              : role == 'driver'
              ? 'Perjalanan saya'
              : 'Pesanan saya',
        ),
        actions: [
          IconButton(
            tooltip: 'Segarkan',
            onPressed: working ? null : () => load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            key: ValueKey(active),
            padding: const EdgeInsets.all(16),
            children: [
              if (notice != null)
                Card(
                  color: mint,
                  child: ListTile(
                    title: Text(notice!),
                    subtitle: const Text('Lihat riwayat'),
                    onTap: () => setState(() {
                      active = false;
                      notice = null;
                    }),
                    trailing: IconButton(
                      tooltip: 'Tutup',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => notice = null),
                    ),
                  ),
                ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Aktif')),
                  ButtonSegment(value: false, label: Text('Riwayat')),
                ],
                selected: {active},
                onSelectionChanged: (s) => setState(() => active = s.first),
              ),
              const SizedBox(height: 16),
              if (!active && items.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${items.length} catatan · Terbaru dahulu'),
                    if (!admin)
                      TextButton.icon(
                        onPressed: working
                            ? null
                            : () => hideHistory(items, all: true),
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('Bersihkan semua'),
                      ),
                  ],
                ),
              if (working) const LinearProgressIndicator(),
              if (error.isNotEmpty) Text(error),
              if (!working && error.isEmpty && items.isEmpty)
                Text(
                  active
                      ? 'Belum ada perjalanan aktif.'
                      : 'Belum ada perjalanan selesai atau dibatalkan.',
                ),
              for (final row in items) card(row),
            ],
          ),
        ),
      ),
    );
  }
}
