part of 'main.dart';

Uri accountApi(String path) {
  const base = String.fromEnvironment('API_BASE');
  return base.isEmpty
      ? Uri.base.resolve('/api/$path')
      : Uri.parse('$base/$path');
}

class AccountGate extends StatefulWidget {
  const AccountGate({super.key});
  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  Map<String, dynamic>? session;
  @override
  Widget build(BuildContext context) {
    final current = session;
    if (current == null) {
      return _AuthForm(onSuccess: (data) => setState(() => session = data));
    }
    return RidesPage(
      session: current,
      onExit: () {
        if (mounted) setState(() => session = null);
      },
    );
  }
}

class _AuthForm extends StatefulWidget {
  final ValueChanged<Map<String, dynamic>> onSuccess;
  const _AuthForm({required this.onSuccess});
  @override
  State<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<_AuthForm> {
  bool register = false, busy = false, hidden = true;
  String error = '';
  final fields = {
    for (final k in [
      'name',
      'nim',
      'email',
      'password',
      'password_confirmation',
    ])
      k: TextEditingController(),
  };
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> send() async {
    if (busy) return;
    final body = {
      for (final e in fields.entries)
        if (register || e.key == 'email' || e.key == 'password')
          e.key: e.key.startsWith('password')
              ? e.value.text
              : e.value.text.trim(),
    };
    if (body.values.any((v) => v.isEmpty)) {
      setState(() => error = 'Lengkapi semua kolom.');
      return;
    }
    if (register && body['password'] != body['password_confirmation']) {
      setState(() => error = 'Konfirmasi kata sandi tidak cocok.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final response = await http
          .post(
            accountApi(register ? 'register' : 'login'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (response.statusCode == 429) {
        error = 'Terlalu banyak percobaan. Tunggu satu menit.';
        return;
      }
      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['token'] is String &&
          data['user'] is Map) {
        widget.onSuccess(data);
      } else {
        final errors = data['errors'];
        error = errors is Map && errors.isNotEmpty
            ? errors.values.first.first.toString()
            : response.statusCode == 401
            ? 'Email atau kata sandi salah.'
            : 'Gagal masuk. Periksa isian dan coba lagi.';
      }
    } catch (_) {
      error = 'Gagal terhubung. Periksa koneksi lalu coba lagi.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(String key, String label, IconData icon) {
    final secret = key.startsWith('password');
    final last = register ? key == 'password_confirmation' : key == 'password';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        key: ValueKey(key),
        controller: fields[key],
        enabled: !busy,
        keyboardType: key == 'email'
            ? TextInputType.emailAddress
            : key == 'nim'
            ? TextInputType.number
            : TextInputType.text,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onSubmitted: last ? (_) => send() : null,
        enableSuggestions: !secret,
        autocorrect: false,
        obscureText: secret && hidden,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: key == 'password'
              ? IconButton(
                  tooltip: hidden
                      ? 'Tampilkan kata sandi'
                      : 'Sembunyikan kata sandi',
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => hidden = !hidden),
                )
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final form = Container(
      padding: EdgeInsets.all(wide ? 34 : 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            register ? 'Buat akun mahasiswa' : 'Masuk ke akunmu',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 18),
          if (register) ...[
            input('name', 'Nama lengkap', Icons.person_outline),
            input('nim', 'NIM', Icons.badge_outlined),
          ],
          input('email', 'Email', Icons.mail_outline),
          input(
            'password',
            register ? 'Kata sandi (minimal 8 karakter)' : 'Kata sandi',
            Icons.lock_outline,
          ),
          if (register)
            input(
              'password_confirmation',
              'Ulangi kata sandi',
              Icons.lock_outline,
            ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          FilledButton(
            onPressed: busy ? null : send,
            child: Text(
              busy
                  ? 'Memproses…'
                  : register
                  ? 'Daftar'
                  : 'Masuk',
            ),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    register = !register;
                    hidden = true;
                    error = '';
                    fields['password']!.clear();
                    fields['password_confirmation']!.clear();
                  }),
            child: Text(
              register ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar',
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 980 : 450),
              child: wide
                  ? Row(
                      children: [
                        const Expanded(child: _Welcome(true)),
                        const SizedBox(width: 24),
                        Expanded(child: form),
                      ],
                    )
                  : Column(
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.two_wheeler, color: teal),
                            SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                'NebengKampus',
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        form,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
