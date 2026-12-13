part of 'main.dart';

class VerificationPage extends StatefulWidget {
  const VerificationPage({
    super.key,
    required this.headers,
    this.onProfile,
    this.onMonitor,
    this.notice = '',
  });
  final VoidCallback? onProfile, onMonitor;
  final String notice;
  final Map<String, String> headers;
  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  Map<String, dynamic> data = {};
  final motor = TextEditingController();
  bool working = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    motor.dispose();
    super.dispose();
  }

  void check(http.Response r) {
    if (r.statusCode >= 400) {
      throw FormatException(
        r.statusCode == 401
            ? 'Silakan masuk kembali.'
            : r.statusCode == 422
            ? 'Periksa isian dan ukuran gambar.'
            : 'Permintaan ditolak. Segarkan halaman dan periksa status.',
      );
    }
  }

  Future<void> load([Future<void> Function()? action]) async {
    if (working) {
      return;
    }
    setState(() {
      working = true;
      error = '';
    });
    try {
      if (action != null) {
        await action();
      }
      final r = await http
          .get(accountApi('verification'), headers: widget.headers)
          .timeout(const Duration(seconds: 15));
      check(r);
      data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Gagal memuat data. Periksa koneksi dan coba lagi.';
    } finally {
      if (mounted) {
        setState(() => working = false);
      }
    }
  }

  Future<void> upload(String kind) async {
    final bike = motor.text.trim();
    if (kind == 'SIM C' && bike.isEmpty) {
      throw const FormatException('Isi data motor dahulu.');
    }
    final file = await picker.openFile(
      acceptedTypeGroups: const [
        picker.XTypeGroup(
          label: 'Foto',
          extensions: ['jpg', 'jpeg', 'png'],
          mimeTypes: ['image/jpeg', 'image/png'],
        ),
      ],
    );
    if (file == null) {
      return;
    }
    if (await file.length() > 2097152) {
      throw const FormatException('Ukuran maksimum 2 MB.');
    }
    final request = http.MultipartRequest('POST', accountApi('verification'));
    request.headers.addAll(widget.headers);
    request.fields['kind'] = kind;
    if (kind == 'SIM C') {
      request.fields['motor'] = bike;
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'document',
        await file.readAsBytes(),
        filename: file.name,
      ),
    );
    check(
      await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 30)),
      ),
    );
  }

  Future<void> review(Map row) async {
    final uri = accountApi("verification/${row['id']}");
    final image = await http
        .get(uri, headers: widget.headers)
        .timeout(const Duration(seconds: 20));
    check(image);
    if (!mounted) {
      return;
    }
    String reason = '';
    final status = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("${row['kind']} · ${row['name']}"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("NIM ${row['nim']}"),
              if (row['motor'] != null) Text(row['motor']),
              Image.memory(image.bodyBytes, width: 420, cacheWidth: 1000),
              TextField(
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Alasan jika ditolak',
                ),
                onChanged: (v) => reason = v.trim(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'Ditolak'),
            child: const Text('Tolak'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'Disetujui'),
            child: const Text('Setujui'),
          ),
        ],
      ),
    );
    if (status == null) {
      return;
    }
    if (status == 'Ditolak' && reason.isEmpty) {
      throw const FormatException(
        'Buka kembali pengajuan dan isi alasan penolakan.',
      );
    }
    check(
      await http
          .post(
            uri,
            headers: widget.headers,
            body: {'status': status, if (status == 'Ditolak') 'reason': reason},
          )
          .timeout(const Duration(seconds: 15)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mine = {for (final r in data['mine'] ?? []) r['kind']: r};
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.onProfile == null ? 'Verifikasi' : 'Admin NebengKampus',
        ),
        actions: [
          if (widget.onProfile != null)
            IconButton(
              tooltip: 'Profil dan keluar',
              onPressed: widget.onProfile,
              icon: const Icon(Icons.account_circle_outlined),
            ),
          IconButton(
            tooltip: 'Segarkan',
            onPressed: working ? null : () => load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (widget.notice.isNotEmpty) Text(widget.notice),
              if (working) const LinearProgressIndicator(),
              if (error.isNotEmpty)
                Text(error, style: const TextStyle(color: Colors.red)),
              if (data['queue'] != null) ...[
                Text(
                  "Pengajuan menunggu (${data['queue'].length})",
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (data['queue'].isEmpty)
                  const Text('Tidak ada pengajuan menunggu.'),
                for (final row in data['queue'])
                  Card(
                    child: ListTile(
                      title: Text("${row['name']} · ${row['kind']}"),
                      subtitle: Text("NIM ${row['nim']}"),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: working ? null : () => load(() => review(row)),
                    ),
                  ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: widget.onMonitor,
                  icon: const Icon(Icons.route_outlined),
                  label: const Text('Pantau perjalanan'),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Ringkasan kampus'),
                  children: [
                    Row(
                      children: [
                        _metric('Akun', data['users'], Icons.people_outline),
                        const SizedBox(width: 8),
                        _metric(
                          'Perjalanan',
                          data['rides'],
                          Icons.route_outlined,
                        ),
                      ],
                    ),
                  ],
                ),
              ] else if (data['mine'] != null) ...[
                Text(
                  'Dokumen saya',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const Text(
                  'KTM untuk memesan. Tambahkan SIM C untuk menawarkan perjalanan. Gunakan gambar simulasi JPG atau PNG, maksimal 2 MB.',
                ),
                for (final kind in ['KTM', 'SIM C'])
                  Card(
                    margin: const EdgeInsets.only(top: 18),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Icon(
                                kind == 'KTM'
                                    ? Icons.school_outlined
                                    : Icons.two_wheeler,
                                color: teal,
                              ),
                              Text(
                                kind,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              _badge(mine[kind]?['status'] ?? 'Belum diajukan'),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (mine[kind]?['reason'] != null)
                            Text(mine[kind]['reason']),
                          if (kind == 'SIM C' &&
                              mine['KTM']?['status'] != 'Disetujui')
                            const Text('Tunggu persetujuan KTM dahulu.')
                          else if (mine[kind] == null ||
                              mine[kind]['status'] == 'Ditolak') ...[
                            if (kind == 'SIM C')
                              TextField(
                                controller: motor,
                                maxLength: 80,
                                decoration: const InputDecoration(
                                  labelText: 'Model, warna, dan pelat motor',
                                ),
                              ),
                            FilledButton(
                              onPressed: working
                                  ? null
                                  : () => load(() => upload(kind)),
                              child: Text('Pilih dan kirim foto $kind'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
