import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/banner_slot.dart';
import '../support/harness.dart';

void main() {
  testWidgets('no ad loaded: the app takes the whole screen, no empty box', (
    t,
  ) async {
    await t.pumpWidget(
      harness(
        const BannerSlot(adUnitId: '', child: SizedBox.expand(key: Key('app'))),
      ),
    );
    expect(find.byKey(const Key('banner_ad')), findsNothing);
    expect(t.getSize(find.byKey(const Key('app'))).height, 600);
  });
}
