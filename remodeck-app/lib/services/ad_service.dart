import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:remodeck/services/free_tier_controller.dart';
import 'package:remodeck/services/usage_timer.dart';

/// Free-tier ads: every [usageDuration] the user chooses between watching a
/// short full-screen (interstitial) ad or upgrading to Pro.
///
/// Interstitials are static images or videos skippable after ~5 seconds —
/// unlike rewarded ads (15–30s, unskippable). To serve static images only,
/// uncheck "Video" in the ad unit's settings in the AdMob console.
class AdService implements UsageClock {
  InterstitialAd? _interstitialAd;
  bool _isLoading = false;

  // Google's official test IDs in debug builds (never click real ads in dev).
  static String get _interstitialAdUnitId {
    if (kDebugMode) {
      return Platform.isIOS
          ? 'ca-app-pub-3940256099942544/4411468910'
          : 'ca-app-pub-3940256099942544/1033173712';
    }
    return Platform.isIOS
        ? 'ca-app-pub-2763721533442169/8098161689'
        : 'ca-app-pub-2763721533442169/8906577400';
  }

  late final UsageTimer _usageTimer = UsageTimer(
    usageDuration,
    () => _timerExpiredController.add(null),
  );
  final _timerExpiredController = StreamController<void>.broadcast();
  Stream<void> get onTimerExpired => _timerExpiredController.stream;

  static const usageDuration = Duration(minutes: 15);

  Future<void> initialize() async {
    try {
      await MobileAds.instance.initialize();
      _loadInterstitialAd();
    } catch (e) {
      // AdMob not configured — app still works without ads
    }
  }

  void _loadInterstitialAd() {
    if (_isLoading || _interstitialAd != null) return;
    _isLoading = true;
    InterstitialAd.load(
      adUnitId: _interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoading = false;
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          _interstitialAd = null;
        },
      ),
    );
  }

  /// Shows the interstitial and completes when it is closed (or immediately
  /// if no ad is available — users are never punished for network issues).
  Future<void> showInterstitial() async {
    final ad = _interstitialAd;
    _interstitialAd = null;
    if (ad == null) {
      _loadInterstitialAd();
      return;
    }

    final completer = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadInterstitialAd();
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _loadInterstitialAd();
        if (!completer.isCompleted) completer.complete();
      },
    );
    try {
      await ad.show();
    } catch (_) {
      if (!completer.isCompleted) completer.complete();
    }
    return completer.future;
  }

  /// Start (or restart) the 15-minute usage timer from the full duration.
  /// [running] false arms it paused until [resumeUsageTimer].
  @override
  void startUsageTimer({bool running = true}) =>
      _usageTimer.restart(running: running);

  /// The timer counts only while connected.
  @override
  void pauseUsageTimer() => _usageTimer.pause();
  @override
  void resumeUsageTimer() => _usageTimer.resume();

  void dispose() {
    _usageTimer.dispose();
    _interstitialAd?.dispose();
    _timerExpiredController.close();
  }
}
