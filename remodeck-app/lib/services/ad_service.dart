import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show ValueNotifier, kDebugMode;
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:remodeck/services/ad_consent.dart';
import 'package:remodeck/services/free_tier_controller.dart';
import 'package:remodeck/services/launch_ad_policy.dart';
import 'package:remodeck/services/usage_timer.dart';

/// Free-tier ads: every [usageDuration] the user chooses between watching a
/// short full-screen (interstitial) ad or upgrading to Pro.
///
/// Interstitials are static images or videos skippable after ~5 seconds —
/// unlike rewarded ads (15–30s, unskippable). To serve static images only,
/// uncheck "Video" in the ad unit's settings in the AdMob console.
/// Google's test ads: debug builds, or a device build made with
/// `--dart-define=REMODECK_TEST_ADS=true` (never tap real ads while testing).
const _testAds = kDebugMode || bool.fromEnvironment('REMODECK_TEST_ADS');

class AdService implements UsageClock {
  AdService({
    AdConsent? consent,
    Future<void> Function()? startSdk,
    void Function(bool coldStart)? loadAds,
  }) : _consent = consent ?? UmpAdConsent(),
       _startSdk = startSdk ?? _startMobileAds,
       _loadAdsOverride = loadAds;

  static Future<void> _startMobileAds() async {
    await MobileAds.instance.initialize();
  }

  final AdConsent _consent;
  final Future<void> Function() _startSdk;

  /// Tests replace the real ad loads (they need the native plugin).
  final void Function(bool coldStart)? _loadAdsOverride;
  bool _sdkStarted = false;

  /// True once consent allows requesting ads (UMP); nothing loads before.
  final adsAllowed = ValueNotifier(false);

  /// True where the user must be able to change their ad consent in Settings.
  final privacyOptionsRequired = ValueNotifier(false);

  InterstitialAd? _interstitialAd;
  bool _isLoading = false;

  // Google's official test IDs in debug builds (never click real ads in dev).
  static String get _interstitialAdUnitId {
    if (_testAds) {
      return Platform.isIOS
          ? 'ca-app-pub-3940256099942544/4411468910'
          : 'ca-app-pub-3940256099942544/1033173712';
    }
    return Platform.isIOS
        ? 'ca-app-pub-2763721533442169/8098161689'
        : 'ca-app-pub-2763721533442169/8906577400';
  }

  // App-open ad (shown when the app is opened). AdMob forbids interstitials
  // on app load; this is the format made for it.
  static String get _appOpenAdUnitId {
    if (_testAds) {
      return Platform.isIOS
          ? 'ca-app-pub-3940256099942544/5575463023'
          : 'ca-app-pub-3940256099942544/9257395921';
    }
    return Platform.isIOS ? _appOpenIosId : '';
  }

  /// The AdMob "App open" ad unit for iOS. Empty = no open ad in release.
  static const _appOpenIosId = 'ca-app-pub-2763721533442169/8141628055';

  /// Bottom banner shown on every screen of the free tier.
  static String get bannerAdUnitId {
    if (_testAds) {
      return Platform.isIOS
          ? 'ca-app-pub-3940256099942544/2934735716'
          : 'ca-app-pub-3940256099942544/6300978111';
    }
    return Platform.isIOS ? 'ca-app-pub-2763721533442169/7156296551' : '';
  }

  final launchPolicy = LaunchAdPolicy()..start();
  AppOpenAd? _appOpenAd;
  DateTime? _appOpenLoadedAt;
  bool _appOpenLoading = false;
  bool _appOpenShowing = false;

  void _loadAppOpenAd({bool coldStart = false}) {
    if (!adsAllowed.value) return;
    final id = _appOpenAdUnitId;
    if (id.isEmpty || _appOpenLoading || _appOpenAd != null) return;
    _appOpenLoading = true;
    AppOpenAd.load(
      adUnitId: id,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpenLoading = false;
          _appOpenAd = ad;
          _appOpenLoadedAt = DateTime.now();
          if (coldStart && launchPolicy.showOnColdStartLoad()) {
            _showAppOpenAd();
          }
        },
        onAdFailedToLoad: (_) => _appOpenLoading = false,
      ),
    );
  }

  /// Back from a long time in the background: show the open ad if ready.
  void onAppResumed({required bool blocked}) {
    if (!launchPolicy.showOnResume() || blocked) {
      _loadAppOpenAd();
      return;
    }
    _showAppOpenAd();
  }

  void onAppPaused() => launchPolicy.onPaused();

  void _showAppOpenAd() {
    final ad = _appOpenAd;
    final loadedAt = _appOpenLoadedAt;
    if (ad == null || loadedAt == null || _appOpenShowing) {
      _loadAppOpenAd();
      return;
    }
    if (!LaunchAdPolicy.isFresh(loadedAt, DateTime.now())) {
      ad.dispose();
      _appOpenAd = null;
      _loadAppOpenAd();
      return;
    }
    _appOpenAd = null;
    _appOpenShowing = true;
    void done(AppOpenAd a) {
      a.dispose();
      _appOpenShowing = false;
      _loadAppOpenAd();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: done,
      onAdFailedToShowFullScreenContent: (a, _) => done(a),
    );
    ad.show();
  }

  late final UsageTimer _usageTimer = UsageTimer(
    usageDuration,
    () => _timerExpiredController.add(null),
  );
  final _timerExpiredController = StreamController<void>.broadcast();
  Stream<void> get onTimerExpired => _timerExpiredController.stream;

  static const usageDuration = Duration(minutes: 10);

  Future<void> initialize() async {
    try {
      final allowed = await _consent.gather();
      privacyOptionsRequired.value = await _consent.privacyOptionsRequired();
      if (!allowed) return;
      await _startAds(coldStart: true);
    } catch (e) {
      // AdMob not configured — app still works without ads
    }
  }

  Future<void> _startAds({bool coldStart = false}) async {
    if (!_sdkStarted) {
      await _startSdk();
      _sdkStarted = true;
    }
    adsAllowed.value = true;
    final load = _loadAdsOverride;
    if (load != null) return load(coldStart);
    _loadAppOpenAd(coldStart: coldStart);
    _loadInterstitialAd();
  }

  /// Lets the user change their ad consent (Settings), then applies it.
  Future<void> showPrivacyOptions() async {
    try {
      await _consent.showPrivacyOptions();
      if (await _consent.gather()) {
        await _startAds();
      } else {
        adsAllowed.value = false;
        _interstitialAd?.dispose();
        _interstitialAd = null;
        _appOpenAd?.dispose();
        _appOpenAd = null;
      }
    } catch (_) {
      // Form unavailable (offline): keep the current choice.
    }
  }

  void _loadInterstitialAd() {
    if (!adsAllowed.value) return;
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

  /// Start (or restart) the 10-minute usage timer from the full duration.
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
    adsAllowed.dispose();
    privacyOptionsRequired.dispose();
    _usageTimer.dispose();
    _interstitialAd?.dispose();
    _appOpenAd?.dispose();
    _timerExpiredController.close();
  }
}
