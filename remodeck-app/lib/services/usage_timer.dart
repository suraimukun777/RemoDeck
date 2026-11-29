import 'dart:async';

/// A countdown that can be paused and resumed without losing remaining time.
/// Used for the free-tier 10-minute gate, which counts only while connected.
class UsageTimer {
  UsageTimer(this.duration, this.onExpired, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _remaining = duration;

  final Duration duration;
  final void Function() onExpired;
  final DateTime Function() _now;

  Duration _remaining;
  Timer? _timer;
  DateTime? _startedAt;
  bool _armed = false;

  bool get isRunning => _timer != null;
  Duration get remaining {
    final s = _startedAt;
    if (_timer == null || s == null) return _remaining;
    final left = _remaining - _now().difference(s);
    return left.isNegative ? Duration.zero : left;
  }

  /// Fresh full countdown. [running] false arms it paused (resume starts it).
  void restart({bool running = true}) {
    _cancel();
    _remaining = duration;
    _armed = true;
    if (running) _run();
  }

  void pause() {
    if (_timer == null) return;
    _remaining = remaining;
    _cancel();
  }

  void resume() {
    if (!_armed || _timer != null) return;
    _run();
  }

  void dispose() {
    _cancel();
    _armed = false;
  }

  void _run() {
    _startedAt = _now();
    _timer = Timer(_remaining, () {
      _timer = null;
      _startedAt = null;
      _armed = false;
      _remaining = duration;
      onExpired();
    });
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _startedAt = null;
  }
}
