import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/launch_ad_policy.dart';

void main() {
  late DateTime now;
  late LaunchAdPolicy p;
  setUp(() {
    now = DateTime(2026, 11, 29, 12);
    p = LaunchAdPolicy(now: () => now)..start();
  });

  test('cold start: shows when loaded within 5 s, only once', () {
    now = now.add(const Duration(seconds: 3));
    expect(p.showOnColdStartLoad(), isTrue);
    expect(p.showOnColdStartLoad(), isFalse);
  });

  test('cold start: a slow load does not pop up mid-use', () {
    now = now.add(const Duration(seconds: 6));
    expect(p.showOnColdStartLoad(), isFalse);
  });

  test('cold start: a load after leaving the app does not show', () {
    p.onPaused();
    expect(p.showOnColdStartLoad(), isFalse);
  });

  test('resume after 30+ min in background shows; short switch does not', () {
    p.onPaused();
    now = now.add(const Duration(minutes: 2));
    expect(p.showOnResume(), isFalse);
    p.onPaused();
    now = now.add(const Duration(minutes: 30));
    expect(p.showOnResume(), isTrue);
    expect(p.showOnResume(), isFalse, reason: 'one ad per return');
  });

  test('resume without a pause never shows', () {
    expect(p.showOnResume(), isFalse);
  });

  test('ads older than 4 hours are stale', () {
    final t = DateTime(2026);
    expect(LaunchAdPolicy.isFresh(t, t.add(const Duration(hours: 3))), isTrue);
    expect(LaunchAdPolicy.isFresh(t, t.add(const Duration(hours: 4))), isFalse);
  });
}
