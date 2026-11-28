import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/screens/pairing_screen.dart';
import '../support/harness.dart';

void main() {
  testWidgets('shows grouped code and cancel', (t) async {
    var cancelled = false;
    await t.pumpWidget(
      harness(
        PairingScreen(
          macName: 'Studio',
          sas: '482913',
          onCancel: () => cancelled = true,
        ),
      ),
    );
    expect(find.text(ja.allowOnMac), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);
    await t.tap(find.text(ja.cancel));
    expect(cancelled, isTrue);
  });

  testWidgets('no code yet shows progress', (t) async {
    await t.pumpWidget(
      harness(PairingScreen(macName: null, sas: null, onCancel: () {})),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('everything is centred horizontally on the screen', (t) async {
    await t.pumpWidget(
      harness(PairingScreen(macName: 'Studio', sas: '482913', onCancel: () {})),
    );
    final screenMid = t.getSize(find.byType(PairingScreen)).width / 2;
    for (final f in [
      find.text('Studio'),
      find.text(ja.allowOnMac),
      find.text('482 913'),
      find.text(ja.cancel),
    ]) {
      expect(t.getCenter(f).dx, moreOrLessEquals(screenMid, epsilon: 4));
    }
  });
}
