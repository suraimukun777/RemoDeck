import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/usage_gate.dart';

void main() {
  test('usage gate shows immediately when no finger is down', () {
    final touching = ValueNotifier(false);
    var shown = 0;
    final g = UsageGate(touching: touching, isPro: () => false, show: () => shown++);
    g.maybeShowUsageGate();
    expect(shown, 1);
  });

  test('usage gate waits until finger lifts from trackpad', () {
    final touching = ValueNotifier(true);
    var shown = 0;
    final g = UsageGate(touching: touching, isPro: () => false, show: () => shown++);
    g.maybeShowUsageGate();
    g.maybeShowUsageGate(); // duplicate call must not double-show
    expect(shown, 0);
    touching.value = false;
    expect(shown, 1);
    touching.value = true;
    touching.value = false;
    expect(shown, 1);
  });

  test('usage gate never shows for Pro, even if Pro arrives while waiting', () {
    final touching = ValueNotifier(true);
    var pro = false;
    var shown = 0;
    final g = UsageGate(touching: touching, isPro: () => pro, show: () => shown++);
    g.maybeShowUsageGate();
    pro = true;
    touching.value = false;
    expect(shown, 0);
    g.maybeShowUsageGate();
    expect(shown, 0);
  });

  test('dispose cancels a pending gate', () {
    final touching = ValueNotifier(true);
    var shown = 0;
    final g = UsageGate(touching: touching, isPro: () => false, show: () => shown++);
    g.maybeShowUsageGate();
    g.dispose();
    touching.value = false;
    expect(shown, 0);
  });
}
