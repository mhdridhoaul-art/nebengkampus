import 'package:flutter_test/flutter_test.dart';
import 'package:nebengkampus/main.dart';

void main() {
  test('Jemput langsung tanpa WhatsApp tetap membuka pencarian Maps', () {
    final uri = driverPickupMap({'stop': 'Royal Plaza', 'phone': null});
    expect(uri.host, 'www.google.com');
    expect(uri.queryParameters['query'], 'Royal Plaza, Surabaya');
  });

  test('Tautan jemput khusus diprioritaskan dan domain asing diabaikan', () {
    const url = 'https://maps.app.goo.gl/Ab123';
    expect(driverPickupMap({'link': url}).toString(), url);
    expect(
      driverPickupMap({'link': 'https://example.org', 'stop': 'A'}).host,
      'www.google.com',
    );
  });
}
