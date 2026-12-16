part of 'main.dart';

class _BookingChat extends StatefulWidget {
  const _BookingChat({
    required this.headers,
    required this.booking,
    required this.name,
  });
  final Map<String, String> headers;
  final String booking;
  final String name;

  @override
  State<_BookingChat> createState() => _BookingChatState();
}

class _BookingChatState extends State<_BookingChat> {
  final draft = TextEditingController();
  final messages = <Map<String, dynamic>>[];
  final random = math.Random.secure();
  Timer? timer;
  bool busy = false;
  bool closed = false;
  bool sending = false;
  String error = '';
  String? retryText;
  String? nonce;

  String newNonce() {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replaceAllMapped(
      RegExp('[xy]'),
      (m) => (m[0] == 'y' ? 8 + random.nextInt(4) : random.nextInt(16))
          .toRadixString(16),
    );
  }

  @override
  void initState() {
    super.initState();
    syncChat();
    timer = Timer.periodic(const Duration(seconds: 4), (_) {
      // On some platforms (notably web) the lifecycle state can be null.
      final state = WidgetsBinding.instance.lifecycleState;
      if (ModalRoute.of(context)?.isCurrent == true &&
          (state == null || state == AppLifecycleState.resumed)) {
        syncChat();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    draft.dispose();
    super.dispose();
  }

  Future<void> syncChat({bool send = false}) async {
    final text = draft.text.trim();
    if (closed || busy || (send && text.isEmpty)) {
      return;
    }
    if (send && text.runes.length > 500) {
      setState(() => error = 'Maksimal 500 karakter.');
      return;
    }
    if (send && retryText != text) {
      retryText = text;
      nonce = newNonce();
    }
    setState(() {
      busy = true;
      sending = send;
    });
    try {
      final response = await http
          .post(
            accountApi('coordination/chat/${widget.booking}'),
            headers: {
              ...widget.headers,
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'after': messages.isEmpty ? 0 : messages.last['id'],
              if (send) 'message': text,
              if (send) 'nonce': nonce,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) {
        return;
      }
      if ([401, 403, 404, 409, 410].contains(response.statusCode)) {
        closed = true;
        timer?.cancel();
        messages.clear();
        draft.clear();
        error = response.statusCode == 410
            ? 'Pesanan telah berakhir. Chat ditutup.'
            : 'Chat tidak tersedia. Kembali ke Penjemputan.';
        return;
      }
      if (response.statusCode == 429) {
        error = 'Terlalu banyak permintaan. Tunggu sebentar.';
        return;
      }
      if (response.statusCode != 200) {
        throw const FormatException();
      }
      final rows = (jsonDecode(response.body)['messages'] as List)
          .cast<Map<String, dynamic>>();
      messages.addAll(rows);
      if (send) {
        draft.clear();
        retryText = null;
        nonce = null;
      }
      error = retryText == null
          ? ''
          : 'Pengiriman belum terkonfirmasi. Coba kirim lagi.';
      if (rows.isNotEmpty && rows.last['mine'] == false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            syncChat();
          }
        });
      }
    } catch (_) {
      error = send
          ? 'Pengiriman belum terkonfirmasi. Coba kirim lagi.'
          : 'Koneksi terputus. Mencoba lagi…';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          sending = false;
        });
      }
    }
  }

  Widget bubble(Map<String, dynamic> message) {
    final mine = message['mine'] == true;
    final date = DateTime.parse(message['time'])
        .toUtc()
        .add(const Duration(hours: 7));
    final stamp =
        "${date.day}/${date.month} · ${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')} WIB";
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .82,
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? teal : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: mine ? teal : border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message['text'],
                  style: TextStyle(
                    color: mine ? Colors.white : ink,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  stamp,
                  style: TextStyle(
                    fontSize: 11,
                    color: mine ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xfff1f7f6),
      appBar: AppBar(title: Text(widget.name, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Chat hanya tersedia selama pesanan aktif.',
                textAlign: TextAlign.center,
              ),
            ),
            if (error.isNotEmpty)
              Padding(padding: const EdgeInsets.all(12), child: Text(error)),
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Text(
                        closed
                            ? ''
                            : busy
                            ? 'Memuat…'
                            : 'Mulai chat untuk mengatur penjemputan.',
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(14),
                      itemCount: messages.length,
                      itemBuilder: (_, index) =>
                          bubble(messages[messages.length - 1 - index]),
                    ),
            ),
            if (!closed)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: draft,
                        readOnly: sending,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          hintText: 'Tulis pesan…',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Kirim pesan',
                      onPressed: busy ? null : () => syncChat(send: true),
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
