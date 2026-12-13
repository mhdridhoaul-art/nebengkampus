import 'package:flutter_test/flutter_test.dart';
import 'package:nebengkampus/main.dart';

void main() {
  test('Iuran mahasiswa dihitung per meter pada setiap batas', () {
    const cases = <int, int?>{
      0: null,
      1: 3000,
      840: 3000,
      1000: 3000,
      1001: 4000,
      2000: 4000,
      2001: 5000,
      3000: 5000,
      3001: 6000,
      5000: 6000,
      5001: 7000,
      7000: 7000,
      7001: 8000,
      7110: 8000,
      8000: 8000,
      8001: 9000,
      9000: 9000,
      9001: 10000,
      10000: 10000,
      10001: 11000,
      100000: 100000,
      100001: null,
    };
    cases.forEach((meters, expected) {
      expect(studentFare(meters), expected, reason: '$meters m');
    });
  });
}
