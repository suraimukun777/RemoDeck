import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/free_tier_controller.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/remote_session.dart';

class FakeClock implements UsageClock {
  final log = <String>[];
  @override
  void startUsageTimer({bool running = true}) => log.add('start($running)');
  @override
  void pauseUsageTimer() => log.add('pause');
  @override
  void resumeUsageTimer() => log.add('resume');
}

class FakePurchase implements PurchaseGateway {
  final ctl = StreamController<PurchaseEvent>.broadcast();
  int buys = 0;
  Object? throwOnBuy;
  @override
  String? get price => '¥480';
  @override
  Stream<PurchaseEvent> get statusStream => ctl.stream;
  @override
  Stream<PurchaseEvent> get userEvents => ctl.stream;
  @override
  Future<void> buyPro() async {
    buys++;
    if (throwOnBuy != null) throw throwOnBuy!;
  }

  @override
  Future<bool> restorePurchases() async => false;
}

void main() {
  late FakeClock clock;
  late FakePurchase purchase;
  late FreeTierController c;
  late bool pro;
  late SessionState state;
  late int gates;

  void setUpController({Duration timeout = const Duration(minutes: 5)}) {
    clock = FakeClock();
    purchase = FakePurchase();
    pro = false;
    state = SessionState.connected;
    gates = 0;
    c = FreeTierController(
      isPro: () => pro,
      isConnected: () => state == SessionState.connected,
      purchase: purchase,
      showGate: () => gates++,
      purchaseTimeout: timeout,
    )..clock = clock;
  }

  group('usage timer follows connection and app lifecycle', () {
    setUp(setUpController);

    test('first connect starts, later connects resume, others pause', () {
      c.onSessionState(SessionState.connected);
      c.onSessionState(SessionState.reconnecting);
      c.onSessionState(SessionState.connected);
      c.onSessionState(SessionState.idle);
      expect(clock.log, ['start(true)', 'pause', 'resume', 'pause']);
    });

    test('Pro never touches the timer', () {
      pro = true;
      c.onSessionState(SessionState.connected);
      expect(clock.log, isEmpty);
    });

    test('backgrounding pauses; foreground resumes only if connected', () {
      c.onSessionState(SessionState.connected);
      clock.log.clear();
      c.onAppPaused();
      expect(clock.log, ['pause']);
      c.onAppResumed();
      expect(clock.log, ['pause', 'resume']);

      clock.log.clear();
      c.onAppPaused();
      state = SessionState.reconnecting;
      c.onAppResumed();
      expect(clock.log, ['pause'], reason: 'next connected status resumes');
      state = SessionState.connected;
      c.onSessionState(SessionState.connected);
      expect(clock.log, ['pause', 'resume']);
    });
  });

  group('upgrade from the usage gate', () {
    setUp(setUpController);

    test('buyPro throwing re-shows the gate', () async {
      purchase.throwOnBuy = StateError('store down');
      await c.upgradeFromGate();
      expect(purchase.buys, 1);
      expect(gates, 1);
      expect(c.awaitingGatePurchase, isFalse);
    });

    test('canceled / failed / unavailable re-show the gate', () async {
      for (final e in [
        PurchaseEvent.canceled,
        PurchaseEvent.failed,
        PurchaseEvent.error,
        PurchaseEvent.unavailable,
      ]) {
        gates = 0;
        await c.upgradeFromGate();
        expect(c.awaitingGatePurchase, isTrue);
        c.onPurchaseEvent(e);
        expect(gates, 1, reason: '$e');
        expect(c.awaitingGatePurchase, isFalse, reason: '$e');
      }
    });

    test(
      'pending (Ask to Buy) restarts the timer and clears the wait',
      () async {
        await c.upgradeFromGate();
        c.onPurchaseEvent(PurchaseEvent.pending);
        expect(c.awaitingGatePurchase, isFalse);
        expect(clock.log, ['start(true)']);
        expect(gates, 0);

        // Disconnected: armed paused.
        clock.log.clear();
        state = SessionState.reconnecting;
        await c.upgradeFromGate();
        c.onPurchaseEvent(PurchaseEvent.pending);
        expect(clock.log, ['start(false)']);
      },
    );

    test('activated clears the wait without a gate', () async {
      await c.upgradeFromGate();
      pro = true;
      c.onPurchaseEvent(PurchaseEvent.activated);
      expect(c.awaitingGatePurchase, isFalse);
      expect(gates, 0);
    });

    test('no store event at all: timeout re-shows the gate', () {
      fakeAsync((fa) {
        setUpController(timeout: const Duration(minutes: 5));
        c.upgradeFromGate();
        fa.flushMicrotasks();
        expect(c.awaitingGatePurchase, isTrue);
        fa.elapse(const Duration(minutes: 4));
        expect(gates, 0);
        fa.elapse(const Duration(minutes: 1));
        expect(c.awaitingGatePurchase, isFalse);
        expect(gates, 1);
      });
    });

    test('timeout does nothing after a resolving event', () {
      fakeAsync((fa) {
        setUpController(timeout: const Duration(minutes: 5));
        c.upgradeFromGate();
        fa.flushMicrotasks();
        c.onPurchaseEvent(PurchaseEvent.canceled);
        expect(gates, 1);
        fa.elapse(const Duration(minutes: 10));
        expect(gates, 1);
      });
    });

    test('events not from the gate are ignored', () {
      c.onPurchaseEvent(PurchaseEvent.canceled);
      c.onPurchaseEvent(PurchaseEvent.pending);
      expect(gates, 0);
      expect(clock.log, isEmpty);
    });

    test('dispose cancels the timeout', () {
      fakeAsync((fa) {
        setUpController(timeout: const Duration(minutes: 5));
        c.upgradeFromGate();
        fa.flushMicrotasks();
        c.dispose();
        fa.elapse(const Duration(minutes: 10));
        expect(gates, 0);
      });
    });
  });
}
