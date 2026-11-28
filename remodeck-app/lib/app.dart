import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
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
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/control_screen.dart';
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
  bool _usageTimerStarted = false;
  bool _usageGateShowing = false;
  bool _awaitingGatePurchase = false;

  // Design tokens
  static const _background = Color(0xFF0F1117);
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);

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
        _purchaseService!.statusStream.listen((status) {
          final ctx = navigatorKey.currentContext;
          if (ctx != null) {
            ScaffoldMessenger.of(
              ctx,
            ).showSnackBar(SnackBar(content: Text(status)));
            if (_proService.isPro) {
              _awaitingGatePurchase = false;
              _adService?.dispose();
              _adService = null;
              _timerSub?.cancel();
              _timerSub = null;
              setState(() {});
            } else if (_awaitingGatePurchase && status != 'Processing...') {
              // Purchase from the usage gate was canceled or failed —
              // show the gate again so the limit can't be bypassed.
              _awaitingGatePurchase = false;
              _usageGate.maybeShowUsageGate();
            }
          }
        });
      } catch (e) {
        debugPrint('IAP init failed: $e');
        _purchaseService = null;
      }

      // Initialize ad service for non-Pro users
      if (!_proService.isPro) {
        try {
          _adService = AdService();
          _adService!.initialize();
          _timerSub = _adService!.onTimerExpired.listen((_) {
            _usageGate.maybeShowUsageGate();
          });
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
        if (_explained && _session.current.state != SessionState.connected) {
          // The browse may have been suspended: restart it.
          _discovery.stop().then((_) => _discovery.start());
        }
      case AppLifecycleState.paused:
        _session.onAppPaused();
      default:
        break;
    }
  }

  void _onSessionStatus(SessionStatus status) {
    switch (status.state) {
      case SessionState.connected:
        _wasConnected = true;
        // Start the 15-minute usage timer on first connection (non-Pro only)
        if (!_proService.isPro) {
          if (!_usageTimerStarted) {
            _usageTimerStarted = true;
            _adService?.startUsageTimer();
          } else {
            _adService?.resumeUsageTimer();
          }
          _usageGate.onBecameShowable();
        }
      case SessionState.failed || SessionState.idle:
        _wasConnected = false;
        _adService?.pauseUsageTimer();
      case SessionState.connecting ||
          SessionState.reconnecting ||
          SessionState.awaitingApproval:
        // keep the control screen if we were connected
        _adService?.pauseUsageTimer();
    }
    setState(() {});
  }

  final navigatorKey = GlobalKey<NavigatorState>();

  /// Every 15 minutes (free tier): watch a short ad or upgrade to Pro.
  void _showUsageTimerDialog() {
    if (_proService.isPro || _usageGateShowing) return;
    final context = navigatorKey.currentContext;
    if (context == null) return;
    _usageGateShowing = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (dialogContext) => PopScope(
            canPop: false,
            child: UsageTimerDialog(
              onWatchAd: () async {
                Navigator.of(dialogContext).pop();
                _usageGateShowing = false;
                await _adService?.showInterstitial();
                _adService?.startUsageTimer(
                  running: _session.current.state == SessionState.connected,
                );
              },
              onUpgradePro: () {
                Navigator.of(dialogContext).pop();
                _usageGateShowing = false;
                if (_purchaseService == null) {
                  _usageGate.maybeShowUsageGate();
                  return;
                }
                _awaitingGatePurchase = true;
                _purchaseService!.buyPro();
              },
            ),
          ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _supervisor.dispose();
    _discovery.dispose();
    _timerSub?.cancel();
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
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _settingsStore.themeMode,
      builder: (context, themeMode, _) => _buildApp(themeMode),
    );
  }

  ThemeData get _theme => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: _background,
    colorScheme: const ColorScheme.dark(surface: _surface, primary: _primary),
    appBarTheme: const AppBarTheme(backgroundColor: _surface, elevation: 0),
  );

  Widget _buildApp(ThemeMode themeMode) {
    return MaterialApp(
      title: 'RemoDeck',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      // TODO(Task 9): real light colors; both themes are dark until then.
      themeMode: themeMode,
      theme: _theme,
      darkTheme: _theme,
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
