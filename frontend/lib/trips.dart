part of 'main.dart';

class TripsPage extends StatefulWidget {
  final Map<String, String> headers;
  final String role;
  final String Function(DateTime) date;
  final String Function(int) money;
  const TripsPage({
    super.key,
    required this.headers,
    required this.date,
    required this.money,
    required this.role,
  });
  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage> {
  late String role = widget.role;
  bool get admin => role == "admin";
  bool active = true, working = false;
  List<dynamic> rows = [];
  String error = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([Map? row, String? action]) async {
    if (working) {
      return;
    }
    setState(() {
      working = true;
      error = '';
    });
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
      final response = await http
          .get(accountApi('trips?role=$role'), headers: widget.headers)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception();
      }
      rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    } catch (_) {
      error = 'Gagal memuat status terbaru. Segarkan atau masuk kembali.';
    } finally {
      if (mounted) {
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
            Text(
              "${admin
                  ? 'Pemantauan'
                  : own
                  ? 'Pengemudi'
                  : 'Penumpang'} · ${row['status']}",
              style: const TextStyle(color: teal, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(row['route'], style: Theme.of(context).textTheme.titleMedium),
            Text(widget.date(DateTime.parse(row['depart']))),
            Text("Iuran · ${widget.money(row['fee'])}"),
            const Divider(height: 24),
            if (admin || !own) Text("Pengemudi · ${row['driver']}"),
            if (own || admin)
              const Text(
                'Penumpang dan titik jemput',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            Text(row['detail'] == '' ? 'Belum ada pesanan' : row['detail']),
            if (row['cancelled_at'] != null)
              Text(
                "Dibatalkan · ${widget.date(DateTime.parse(row['cancelled_at']))}",
              ),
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
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!admin) ...[
                DropdownButton<String>(
                  isExpanded: true,
                  value: role,
                  items: const [
                    DropdownMenuItem(
                      value: 'passenger',
                      child: Text('Aktivitas sebagai penumpang'),
                    ),
                    DropdownMenuItem(
                      value: 'driver',
                      child: Text('Aktivitas sebagai pengemudi'),
                    ),
                  ],
                  onChanged: working
                      ? null
                      : (v) {
                          if (v != null && v != role) {
                            setState(() {
                              role = v;
                              rows = [];
                            });
                            load();
                          }
                        },
                ),
                const Text(
                  'Pilihan ini hanya menyaring daftar. Ubah peran di Profil.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 16),
              ],
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Aktif')),
                  ButtonSegment(value: false, label: Text('Riwayat')),
                ],
                selected: {active},
                onSelectionChanged: (s) => setState(() => active = s.first),
              ),
              const SizedBox(height: 16),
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
