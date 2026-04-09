import 'dart:async';
import 'dart:io' show Platform;
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  InterstitialAd? _interstitialAd;
  RewardedAd? _rewardedAd;

  // Platform-specific ad unit IDs
  static String get _interstitialAdUnitId => Platform.isIOS
      ? 'ca-app-pub-2763721533442169/8098161689'
      : 'ca-app-pub-2763721533442169/8906577400';

  static String get _rewardedAdUnitId => Platform.isIOS
      ? 'ca-app-pub-2763721533442169/6014923829'
      : 'ca-app-pub-2763721533442169/6280414068';

  Timer? _usageTimer;
  final _timerExpiredController = StreamController<void>.broadcast();
  Stream<void> get onTimerExpired => _timerExpiredController.stream;

  static const usageDuration = Duration(minutes: 15);

  Future<void> initialize() async {
    try {
      await MobileAds.instance.initialize();
      _loadInterstitialAd();
      _loadRewardedAd();
    } catch (e) {
      // AdMob not configured yet — app still works without ads
    }
  }

  void _loadInterstitialAd() {
    InterstitialAd.load(
      adUnitId: _interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitialAd = ad,
        onAdFailedToLoad: (error) => _interstitialAd = null,
      ),
    );
  }

  void _loadRewardedAd() {
    RewardedAd.load(
      adUnitId: _rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewardedAd = ad,
        onAdFailedToLoad: (error) => _rewardedAd = null,
      ),
    );
  }

  /// Show interstitial ad (app launch).
  Future<void> showInterstitial() async {
    if (_interstitialAd != null) {
      _interstitialAd!.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _loadInterstitialAd();
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          ad.dispose();
          _loadInterstitialAd();
        },
      );
      await _interstitialAd!.show();
      _interstitialAd = null;
    }
  }

  /// Show rewarded ad (15-min timer expired).
  /// Returns true if user watched the ad, false if skipped/failed.
  Future<bool> showRewarded() async {
    if (_rewardedAd == null) {
      // Ad not loaded, grant time anyway (don't punish for network issues)
      _loadRewardedAd();
      return true;
    }

    final completer = Completer<bool>();

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadRewardedAd();
        if (!completer.isCompleted) completer.complete(false);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _loadRewardedAd();
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    await _rewardedAd!.show(
      onUserEarnedReward: (ad, reward) {
        if (!completer.isCompleted) completer.complete(true);
      },
    );
    _rewardedAd = null;

    return completer.future;
  }

  /// Start the 15-minute usage timer.
  void startUsageTimer() {
    _usageTimer?.cancel();
    _usageTimer = Timer(usageDuration, () {
      _timerExpiredController.add(null);
    });
  }

  /// Reset timer (after watching rewarded ad).
  void resetUsageTimer() {
    startUsageTimer();
  }

  void dispose() {
    _usageTimer?.cancel();
    _interstitialAd?.dispose();
    _rewardedAd?.dispose();
    _timerExpiredController.close();
  }
}
