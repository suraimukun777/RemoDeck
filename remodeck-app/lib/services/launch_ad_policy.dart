/// When the free tier shows a full-screen ad on opening the app: on a cold
/// launch if the ad is ready quickly, and when coming back after a long time
/// in the background (short app switches — e.g. checking a message while
/// using the remote — never show one).
class LaunchAdPolicy {
  LaunchAdPolicy({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// A cold-launch ad that loads later than this is kept for the next open
  /// instead of interrupting the user mid-use.
  static const coldStartWindow = Duration(seconds: 5);

  /// Minimum time in the background before returning counts as "opening".
  static const minBackground = Duration(minutes: 30);

  /// AdMob app-open ads expire 4 hours after loading.
  static const adLifetime = Duration(hours: 4);

  late final DateTime _launchedAt = _now();
  DateTime? _pausedAt;
  bool _coldStartUsed = false;

  void start() => _launchedAt;

  /// Called when the ad finishes loading during a cold launch.
  bool showOnColdStartLoad() {
    if (_coldStartUsed) return false;
    _coldStartUsed = true;
    return _now().difference(_launchedAt) <= coldStartWindow;
  }

  void onPaused() {
    _coldStartUsed = true; // a late load never pops up after a switch
    _pausedAt = _now();
  }

  /// True when returning from the background should show the ad.
  bool showOnResume() {
    final p = _pausedAt;
    _pausedAt = null;
    return p != null && _now().difference(p) >= minBackground;
  }

  static bool isFresh(DateTime loadedAt, DateTime now) =>
      now.difference(loadedAt) < adLifetime;
}
