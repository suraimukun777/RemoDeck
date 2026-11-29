import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/usage_gate.dart';
import 'package:remodeck/services/usage_timer.dart';

void main() {
  test('usage gate shows immediately when no finger is down', () {
    final touching = ValueNotifier(false);
    var shown = 0;
    final g = UsageGate(
      touching: touching,
      isPro: () => false,
      show: () => shown++,
    );
    g.maybeShowUsageGate();
    expect(shown, 1);
  });

  test('usage gate waits until finger lifts from trackpad', () {
    final touching = ValueNotifier(true);
    var shown = 0;
    final g = UsageGate(
      touching: touching,
      isPro: () => false,
      show: () => shown++,
    );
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
    final g = UsageGate(
      touching: touching,
      isPro: () => pro,
      show: () => shown++,
    );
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
    final g = UsageGate(
      touching: touching,
      isPro: () => false,
      show: () => shown++,
    );
    g.maybeShowUsageGate();
    g.dispose();
    touching.value = false;
    expect(shown, 0);
  });

  test('gate defers while not connected and shows on reconnect', () {
    final touching = ValueNotifier(false);
    var connected = false;
    var shown = 0;
    final g = UsageGate(
      touching: touching,
      isPro: () => false,
      show: () => shown++,
      canShow: () => connected,
    );
    g.maybeShowUsageGate();
    expect(shown, 0);
    connected = true;
    g.onBecameShowable();
    expect(shown, 1);
    g.onBecameShowable();
    expect(shown, 1);
  });

  test('gate waiting for finger lift defers if disconnected meanwhile', () {
    final touching = ValueNotifier(true);
    var connected = true;
    var shown = 0;
    final g = UsageGate(
      touching: touching,
      isPro: () => false,
      show: () => shown++,
      canShow: () => connected,
    );
    g.maybeShowUsageGate();
    connected = false;
    touching.value = false;
    expect(shown, 0);
    connected = true;
    g.onBecameShowable();
    expect(shown, 1);
  });

  test('usage timer counts only while running; pause keeps remaining', () {
    fakeAsync((fa) {
      final start = fa.getClock(DateTime(2026));
      var expired = 0;
      final t = UsageTimer(
        const Duration(minutes: 15),
        () => expired++,
        now: () => start.now(),
      );
      t.restart();
      fa.elapse(const Duration(minutes: 10));
      t.pause();
      expect(t.remaining, const Duration(minutes: 5));
      fa.elapse(const Duration(minutes: 30));
      expect(expired, 0);
      t.resume();
      fa.elapse(const Duration(minutes: 4));
      expect(expired, 0);
      fa.elapse(const Duration(minutes: 1));
      expect(expired, 1);
      t.resume(); // expired: stays off until restarted
      fa.elapse(const Duration(minutes: 30));
      expect(expired, 1);
    });
  });

  test('usage timer armed paused starts on resume', () {
    fakeAsync((fa) {
      var expired = 0;
      final t = UsageTimer(const Duration(minutes: 15), () => expired++);
      t.restart(running: false);
      fa.elapse(const Duration(hours: 1));
      expect(expired, 0);
      t.resume();
      fa.elapse(const Duration(minutes: 15));
      expect(expired, 1);
    });
  });
}
