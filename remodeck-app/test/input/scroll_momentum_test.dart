import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/input/scroll_momentum.dart';

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  test('a quick flick gives a fling velocity in points per second', () {
    final m = ScrollMomentum();
    for (var i = 0; i <= 5; i++) {
      m.add(ms(i * 16), const Offset(0, 16)); // 1000 pt/s downwards
    }
    final v = m.flingVelocity(ms(80))!;
    expect(v.dy, closeTo(1000, 1));
    expect(v.dx, 0);
  });

  test('a slow drag or a pause before lifting does not fling', () {
    final slow = ScrollMomentum();
    for (var i = 0; i <= 5; i++) {
      slow.add(ms(i * 16), const Offset(0, 2)); // 125 pt/s
    }
    expect(slow.flingVelocity(ms(80)), isNull);

    final paused = ScrollMomentum();
    for (var i = 0; i <= 5; i++) {
      paused.add(ms(i * 16), const Offset(0, 16));
    }
    expect(paused.flingVelocity(ms(400)), isNull, reason: 'held still 300ms');
  });

  test('the fling slows down and stops after a finite distance', () {
    var v = const Offset(0, 1500);
    var total = 0.0;
    var ticks = 0;
    while (true) {
      final s = ScrollMomentum.step(v, ms(16));
      if (s == null) break;
      total += s.$1.dy;
      expect(s.$2.dy, lessThan(v.dy));
      v = s.$2;
      ticks++;
    }
    expect(ticks, inInclusiveRange(30, 200)); // ~0.5–3 s
    expect(total, inInclusiveRange(400, 800)); // ~ v / ln(1/k)
  });

  test('absurd speeds are capped', () {
    final m = ScrollMomentum();
    m.add(ms(0), const Offset(0, 500));
    m.add(ms(1), const Offset(0, 500));
    expect(m.flingVelocity(ms(1))!.dy, ScrollMomentum.maxSpeed);
  });
}
