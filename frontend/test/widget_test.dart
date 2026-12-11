import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nebengkampus/main.dart';

void main() {
  testWidgets('Pengguna dapat beralih ke formulir pengemudi', (tester) async {
    await tester.pumpWidget(MaterialApp(home: RidesPage()));

    expect(find.text('Cari tebengan'), findsOneWidget);

    await tester.tap(find.text('Raka · Pengemudi'));
    await tester.pumpAndSettle();

    expect(find.text('Terbitkan perjalanan'), findsOneWidget);
  });
}