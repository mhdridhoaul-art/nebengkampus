import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nebengkampus/main.dart';

void main() {
  testWidgets('Form daftar meminta NIM dan konfirmasi', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AccountGate()));
    expect(find.text('Masuk'), findsOneWidget);
    await tester.tap(find.text('Belum punya akun? Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('NIM'), findsOneWidget);
    expect(find.text('Ulangi kata sandi'), findsOneWidget);
  });
  testWidgets('Perubahan peran tersedia dari profil', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RidesPage(
          session: const {
            'token': 'test',
            'user': {'name': 'Uji'},
          },
          onExit: () {},
        ),
      ),
    );
    expect(find.text('Cari tebengan'), findsOneWidget);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Jadi pengemudi'), findsOneWidget);
    expect(find.text('Tawarkan perjalanan'), findsNothing);
  });
}
