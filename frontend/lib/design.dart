part of 'main.dart';

class _CampusArt extends CustomPainter {
  const _CampusArt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 200);
    final paint = Paint();
    void box(double x, double y, double w, double h, Color color) {
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint..color = color);
    }

    const sky = Color(0xff50c7ad),
        lime = Color(0xffdbf78b),
        sea = Color(0xff10877b);
    canvas.drawCircle(const Offset(267, 70), 48, paint..color = lime);
    for (int i = 0; i < 15; i++) {
      final h = 30.0 + i * 19 % 54;
      box(i * 26.0, 160.0 - h, 24, h, sea);
    }
    box(96, 82, 175, 75, sky);
    box(158, 55, 52, 102, mint);
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 10; j++) {
        box(102.0 + j * 17.0, 92.0 + i * 17.0, 10, 9, teal);
      }
    }
    box(169, 120, 30, 37, ink);
    canvas.drawPath(
      Path()
        ..moveTo(147, 57)
        ..lineTo(184, 31)
        ..lineTo(221, 57)
        ..close(),
      paint..color = lime,
    );
    canvas.drawCircle(const Offset(184, 72), 10, paint..color = ink);
    canvas.drawLine(
      const Offset(184, 66),
      const Offset(184, 73),
      paint
        ..color = mint
        ..strokeWidth = 2,
    );
    canvas.drawLine(const Offset(184, 73), const Offset(189, 76), paint);
    for (final x in [35.0, 78.0, 285.0, 330.0]) {
      box(x - 2, 126, 4, 38, mint);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, 115.0 + x % 10),
          width: 34,
          height: 64,
        ),
        paint..color = x == 78 || x == 330 ? sky : lime,
      );
    }
    box(0, 157, 360, 4, sky);
    for (int j = 0; j < 12; j++) {
      box(j * 32.0, 181, 17, 2, sky);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CampusArt oldDelegate) => false;
}

class _Welcome extends StatelessWidget {
  final bool wide;
  const _Welcome(this.wide);
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [ink, teal],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.all(wide ? 32 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.two_wheeler, size: 30, color: Color(0xffdbf78b)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'NebengKampus',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (wide) ...[
                const SizedBox(height: 44),
                const Text(
                  'Satu arah?\nBerangkat bareng.',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 34,
                    height: 1.13,
                    color: Colors.white,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'UNESA Ketintang  ·  Surabaya',
                style: TextStyle(color: Color(0xffb4eddf)),
              ),
            ],
          ),
        ),
        if (wide)
          const AspectRatio(
            aspectRatio: 1.8,
            child: CustomPaint(painter: _CampusArt()),
          ),
      ],
    ),
  );
}

Widget _badge(String text) {
  final lower = text.toLowerCase();
  final color = lower.contains('batal') || lower.contains('ditolak')
      ? const Color(0xffac3541)
      : lower.contains('menunggu') || lower.contains('belum')
      ? const Color(0xff885008)
      : lower.contains('dipesan')
      ? const Color(0xff2359ac)
      : teal;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: color.withAlpha(22),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
    ),
  );
}

Widget _metric(String label, Object? value, IconData icon) => Expanded(
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
    decoration: BoxDecoration(
      color: ink,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        Icon(icon, color: const Color(0xffaeecd4)),
        const SizedBox(height: 8),
        Text(
          '$value',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ],
    ),
  ),
);

Widget _journey(String start, String end) => Row(
  children: [
    const Column(
      children: [
        Icon(Icons.trip_origin, color: teal, size: 18),
        SizedBox(
          height: 13,
          child: VerticalDivider(color: teal, thickness: 1.5),
        ),
        Icon(Icons.location_on, color: ink, size: 19),
      ],
    ),
    const SizedBox(width: 10),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            start,
            style: const TextStyle(
              fontSize: 16,
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            end,
            style: const TextStyle(
              fontSize: 18,
              color: ink,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  ],
);
