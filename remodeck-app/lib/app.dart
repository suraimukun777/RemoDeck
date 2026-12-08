import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/session_supervisor.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/ad_service.dart';
import 'package:remodeck/services/free_tier_controller.dart';
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/control_screen.dart';
import 'package:remodeck/widgets/banner_slot.dart';
import 'package:remodeck/widgets/session_listener.dart';
import 'package:remodeck/screens/settings_screen.dart';
import 'package:remodeck/services/usage_gate.dart';
import 'package:remodeck/widgets/usage_timer_dialog.dart';

/// Root app widget — manages service initialization and navigation.
class RemoDeckApp extends StatefulWidget {
  final SharedPreferences prefs;

  const RemoDeckApp({super.key, required this.prefs});

  @override
  State<RemoDeckApp> createState() => _RemoDeckAppState();
}

class _RemoDeckAppState extends State<RemoDeckApp> with WidgetsBindingObserver {
  // Single shared instances (IdentityStore / PairedMacStore serialize per
  // instance).
  static final _kv = FlutterSecureKV();
  final _identity = IdentityStore(_kv);
  final _pairedMacs = PairedMacStore(_kv);
  late final RemoteSession _session;
  StreamSubscription<SessionStatus>? _sessionSub;
  late final DiscoveryService _discovery;
  late final SessionSupervisor _supervisor;
  late final SettingsStore _settingsStore;
  late final ProService _proService;
  PurchaseService? _purchaseService;
  AdService? _adService;
  StreamSubscription<void>? _timerSub;

  /// True while a finger is on the trackpad (defers the ad gate).
  final _trackpadTouching = ValueNotifier<bool>(false);
  late final UsageGate _usageGate;

  bool _wasConnected =
      false; // connected at some point since the last idle/failed
  bool _usageGateShowing = false;
  late final FreeTierController _freeTier;

  @override
  void initState() {
    super.initState();
    _session = RemoteSession(
      identity: _identity,
      paired: _pairedMacs,
      connect: connectWebSocket,
    );
    _discovery = DiscoveryService(BonsoirBrowser(), _pairedMacs);
    _settingsStore = SettingsStore(widget.prefs);
    _proService = ProService(widget.prefs);
    _usageGate = UsageGate(
      touching: _trackpadTouching,
      isPro: () => _proService.isPro,
      show: _showUsageTimerDialog,
      canShow: () => _session.current.state == SessionState.connected,
    );
    // Ads and IAP are not available on web
    if (!kIsWeb) {
      try {
        _purchaseService = PurchaseService(_proService);
        _purchaseService!.initialize();
      } catch (e) {
        debugPrint('IAP init failed: $e');
        _purchaseService = null;
      }
    }
    _freeTier = FreeTierController(
      isPro: () => _proService.isPro,
      isConnected: () => _session.current.state == SessionState.connected,
      showGate: _usageGate.maybeShowUsageGate,
      purchase: _purchaseService,
    );
    final purchases = _purchaseService;
    if (purchases != null) {
      // SnackBars only for purchases / restores the user started.
      purchases.userEvents.listen((status) {
        final ctx = navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              content: Text(
                purchaseEventMessage(AppLocalizations.of(ctx), status),
              ),
            ),
          );
        }
      });
      purchases.statusStream.listen((status) {
        _freeTier.onPurchaseEvent(status);
        if (_proService.isPro) {
          // Pro arrived (e.g. after the gate's purchase timeout re-showed
          // it): close an open gate — there is nothing left to choose.
          final gate = _gateDialogContext;
          if (_usageGateShowing && gate != null && gate.mounted) {
            Navigator.of(gate).pop();
          }
          _usageGateShowing = false;
          _gateDialogContext = null;
          _freeTier.clock = null;
          _adService?.dispose();
          _adService = null;
          _timerSub?.cancel();
          _timerSub = null;
          if (mounted) setState(() {});
        }
      });
    }
    if (!kIsWeb) {
      // Initialize ad service for non-Pro users
      if (!_proService.isPro) {
        try {
          _adService = AdService();
          _adService!.initialize();
          _timerSub = _adService!.onTimerExpired.listen((_) {
            _usageGate.maybeShowUsageGate();
          });
          _freeTier.clock = _adService;
        } catch (e) {
          debugPrint('Ad init failed: $e');
          _adService = null;
        }
      }
    }

    _sessionSub = _session.status.listen(_onSessionStatus);
    WidgetsBinding.instance.addObserver(this);
    _supervisor = SessionSupervisor(
      session: _session,
      discovery: _discovery,
      paired: _pairedMacs,
      prefs: widget.prefs,
    )..start();
    _supervisor.launchResume();
  }

  /// Keep the control screen while a session that was connected reconnects
  /// (including a re-resume to a rediscovered endpoint).
  bool get _showHome =>
      _wasConnected &&
      (_session.current.state == SessionState.connected ||
          _session.current.state == SessionState.reconnecting ||
          _session.current.state == SessionState.connecting);

  bool get _explained => _supervisor.explained;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _session.onAppResumed();
        _freeTier.onAppResumed();
        _adService?.onAppResumed(blocked: _usageGateShowing);
        if (_explained && _session.current.state != SessionState.connected) {
          // The browse may have been suspended: restart it.
          _discovery.stop().then((_) => _discovery.start());
        }
      case AppLifecycleState.paused:
        _session.onAppPaused();
        // Background time is not usage.
        _freeTier.onAppPaused();
        _adService?.onAppPaused();
      default:
        break;
    }
  }

  void _onSessionStatus(SessionStatus status) {
    // The 10-minute usage timer counts only while connected (non-Pro).
    _freeTier.onSessionState(status.state);
    switch (status.state) {
      case SessionState.connected:
        _wasConnected = true;
        if (!_proService.isPro) _usageGate.onBecameShowable();
      case SessionState.failed || SessionState.idle:
        _wasConnected = false;
      case SessionState.connecting ||
          SessionState.reconnecting ||
          SessionState.awaitingApproval:
        // keep the control screen if we were connected
        break;
    }
    setState(() {});
  }

  final navigatorKey = GlobalKey<NavigatorState>();
  BuildContext? _gateDialogContext;

  /// Every 10 minutes (free tier): watch a short ad or upgrade to Pro.
  void _showUsageTimerDialog() {
    if (_proService.isPro || _usageGateShowing) return;
    final context = navigatorKey.currentContext;
    if (context == null) return;
    _usageGateShowing = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _gateDialogContext = dialogContext;
        return PopScope(
          canPop: false,
          child: UsageTimerDialog(
            onWatchAd: () async {
              Navigator.of(dialogContext).pop();
              _usageGateShowing = false;
              _gateDialogContext = null;
              await _adService?.showInterstitial();
              _adService?.startUsageTimer(
                running: _session.current.state == SessionState.connected,
              );
            },
            onUpgradePro: () {
              Navigator.of(dialogContext).pop();
              _usageGateShowing = false;
              _gateDialogContext = null;
              // Re-shows the gate on error / cancel / timeout; Ask to Buy
              // (pending) restarts the usage timer.
              _freeTier.upgradeFromGate();
            },
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _supervisor.dispose();
    _discovery.dispose();
    _timerSub?.cancel();
    _freeTier.dispose();
    _adService?.dispose();
    _purchaseService?.dispose();
    _sessionSub?.cancel();
    _session.dispose();
    _usageGate.dispose();
    _trackpadTouching.dispose();
    _settingsStore.dispose();
    super.dispose();
  }

  Widget _settingsScreen() => SettingsScreen(
    settingsStore: _settingsStore,
    proService: _proService,
    purchaseService: _purchaseService,
    session: _session,
    paired: _pairedMacs,
    identity: _identity,
    onPairedChanged: _discovery.refresh,
    adPrivacyRequired: _adService?.privacyOptionsRequired,
    onAdPrivacyOptions: _adService?.showPrivacyOptions,
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _settingsStore.themeMode,
      builder: (context, themeMode, _) => _buildApp(themeMode),
    );
  }

  static final _lightTheme = buildTheme(Brightness.light);
  static final _darkTheme = buildTheme(Brightness.dark);

  Widget _buildApp(ThemeMode themeMode) {
    return MaterialApp(
      title: 'RemoDeck',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      themeMode: themeMode,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // Free tier: a banner under every screen (gone once Pro).
      builder:
          (context, child) =>
              _adService == null || child == null
                  ? child ?? const SizedBox.shrink()
                  : BannerSlot(
                    adUnitId: AdService.bannerAdUnitId,
                    enabled: _adService!.adsAllowed,
                    child: child,
                  ),
      home: SessionListener(
        session: _session,
        child:
            _showHome
                ? ControlScreen(
                  session: _session,
                  settings: _settingsStore,
                  trackpadTouching: _trackpadTouching,
                  onOpenSettings: () {
                    navigatorKey.currentState?.push(
                      MaterialPageRoute(builder: (_) => _settingsScreen()),
                    );
                  },
                )
                : ConnectFlow(
                  session: _session,
                  discovery: _discovery,
                  paired: _pairedMacs,
                  prefs: widget.prefs,
                ),
      ),
    );
  }
}
