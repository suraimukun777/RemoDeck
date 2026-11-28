import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/screens/pairing_screen.dart';
import 'package:remodeck/screens/strings_tmp.dart';

void main() {
  testWidgets('shows grouped code and cancel', (t) async {
    var cancelled = false;
    await t.pumpWidget(
      MaterialApp(
        home: PairingScreen(
          macName: 'Studio',
          sas: '482913',
          onCancel: () => cancelled = true,
        ),
      ),
    );
    expect(find.text(kAllowOnMac), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);
    await t.tap(find.text(kCancel));
    expect(cancelled, isTrue);
  });

  testWidgets('no code yet shows progress', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PairingScreen(macName: null, sas: null, onCancel: () {}),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
