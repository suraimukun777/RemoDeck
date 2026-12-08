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

  testWidgets('ads not allowed yet: no banner is requested', (t) async {
    final allowed = ValueNotifier(false);
    await t.pumpWidget(
      harness(
        BannerSlot(
          adUnitId: 'ca-app-pub-3940256099942544/2934735716',
          enabled: allowed,
          child: const SizedBox.expand(key: Key('app')),
        ),
      ),
    );
    await t.pump();
    // A request would call the native plugin, which tests don't have.
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('banner_ad')), findsNothing);
    expect(t.getSize(find.byKey(const Key('app'))).height, 600);
  });
}
