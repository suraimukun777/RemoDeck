import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Two-finger scroll feel: how far the Mac scrolls per point the fingers
/// move, and the fling that keeps going after the fingers lift (like a Mac
/// trackpad).
class ScrollMomentum {
  /// Mac scroll pixels per iPhone point of finger travel.
  static const gain = 1.0;

  /// Only the last [window] of movement decides the fling velocity.
  static const window = Duration(milliseconds: 100);

  /// Slower lifts than this (points/s) just stop.
  static const minFlingSpeed = 250.0;

  /// The fling stops once it is slower than this (points/s).
  static const stopSpeed = 40.0;

  /// Fraction of velocity kept per second (exponential friction).
  static const keepPerSecond = 0.13;

  static const maxSpeed = 6000.0;

  final _samples = <(Duration, Offset)>[];

  void reset() => _samples.clear();

  /// One movement of the finger centroid at event time [t].
  void add(Duration t, Offset delta) {
    _samples.add((t, delta));
    _samples.removeWhere((s) => t - s.$1 > window);
  }

  /// Fling velocity (points/s) at lift time [t], or null for no fling.
  Offset? flingVelocity(Duration t) {
    final recent = _samples.where((s) => t - s.$1 <= window).toList();
    _samples.clear();
    if (recent.length < 2) return null;
    final span = t - recent.first.$1;
    if (span <= Duration.zero) return null;
    var sum = Offset.zero;
    for (final s in recent.skip(1)) {
      sum += s.$2;
    }
    final secs = span.inMicroseconds / 1e6;
    var v = sum / secs;
    if (v.distance < minFlingSpeed) return null;
    if (v.distance > maxSpeed) v = v / v.distance * maxSpeed;
    return v;
  }

  /// Advances a fling by [dt]: the distance to scroll this step and the new
  /// velocity, or null when the fling has stopped.
  static (Offset, Offset)? step(Offset velocity, Duration dt) {
    final secs = dt.inMicroseconds / 1e6;
    final next = velocity * math.pow(keepPerSecond, secs).toDouble();
    if (next.distance < stopSpeed) return null;
    return ((velocity + next) / 2 * secs, next);
  }
}
