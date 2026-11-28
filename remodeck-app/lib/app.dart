import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/ad_service.dart';
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/home_screen.dart';
import 'package:remodeck/widgets/session_listener.dart';
import 'package:remodeck/screens/settings_screen.dart';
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
  StreamSubscription<List<DiscoveredMac>>? _macSub;
  MacEndpoint? _lastAt;
  late final SettingsStore _settingsStore;
  late final ProService _proService;
  PurchaseService? _purchaseService;
  AdService? _adService;
  StreamSubscription<void>? _timerSub;

  bool _isConnected = false;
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
              _showUsageTimerDialog();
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
            _showUsageTimerDialog();
          });
        } catch (e) {
          debugPrint('Ad init failed: $e');
          _adService = null;
        }
      }
    }

    _sessionSub = _session.status.listen(_onSessionStatus);
    WidgetsBinding.instance.addObserver(this);
    _macSub = _discovery.macs.listen(_onDiscovered);
    _launchResume();
  }

  /// A Mac that restarted may be advertised on a new address/port: while we
  /// are reconnecting to it, follow the discovered endpoint.
  Future<void> _onDiscovered(List<DiscoveredMac> macs) async {
    final cur = _session.current;
    if (cur.state != SessionState.reconnecting || cur.macId == null) return;
    final e =
        macs.where((m) => m.endpoint.id == cur.macId).firstOrNull?.endpoint;
    if (e == null) return;
    try {
      final mac = await _pairedMacs.byId(cur.macId!);
      if (mac == null || !mounted) return;
      final last = _lastAt;
      final known =
          last != null
              ? (last.host == e.host && last.port == e.port)
              : (mac.lastHost == e.host && mac.lastPort == e.port);
      if (known || _session.current.state != SessionState.reconnecting) return;
      _lastAt = e;
      _session.resume(mac, e);
    } on FormatException {
      return;
    }
  }

  bool get _explained =>
      widget.prefs.getBool(kLocalNetworkExplainedKey) ?? false;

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

  /// Launch: resume the last used Mac, preferring its discovered endpoint
  /// over the last known host/port.
  Future<void> _launchResume() async {
    try {
      final id = await _pairedMacs.lastUsedId();
      final mac = id == null ? null : await _pairedMacs.byId(id);
      if (mac == null) return;
      final found = _discovery.macs
          .map(
            (l) =>
                l.where((m) => m.endpoint.id == mac.id).firstOrNull?.endpoint,
          )
          .firstWhere((e) => e != null)
          .timeout(const Duration(seconds: 3))
          .then<MacEndpoint?>((e) => e)
          .catchError((_) => null);
      await _discovery.start();
      _discovery.refresh();
      var at = await found;
      if (at == null && mac.lastHost != null && mac.lastPort != null) {
        at = MacEndpoint(
          name: mac.name,
          host: mac.lastHost!,
          port: mac.lastPort!,
          id: mac.id,
        );
      }
      if (at == null || !mounted) return;
      if (_session.current.state == SessionState.idle) {
        _lastAt = at;
        _session.resume(mac, at);
      }
    } catch (e) {
      debugPrint('Launch resume skipped: $e');
    }
  }

  void _onSessionStatus(SessionStatus status) {
    if (status.state == SessionState.connected) {
      _wasConnected = true;
      if (!_isConnected) {
        setState(() => _isConnected = true);
        // Start the 15-minute usage timer on first connection (non-Pro only)
        if (!_proService.isPro && !_usageTimerStarted) {
          _usageTimerStarted = true;
          _adService?.startUsageTimer();
        }
      }
    } else if (status.state == SessionState.failed ||
        status.state == SessionState.idle) {
      _wasConnected = false;
      if (_isConnected) setState(() => _isConnected = false);
    } else if (_isConnected && status.state != SessionState.reconnecting) {
      setState(() => _isConnected = false);
    } else {
      // reconnecting: keep the control screen if we were connected.
      setState(() {});
    }
  }

  void _onDisconnect() {
    _session.disconnect();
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
                _adService?.startUsageTimer();
              },
              onUpgradePro: () {
                Navigator.of(dialogContext).pop();
                _usageGateShowing = false;
                if (_purchaseService == null) {
                  _showUsageTimerDialog();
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
    _macSub?.cancel();
    _discovery.dispose();
    _timerSub?.cancel();
    _adService?.dispose();
    _purchaseService?.dispose();
    _sessionSub?.cancel();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RemoDeck',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        colorScheme: const ColorScheme.dark(
          surface: _surface,
          primary: _primary,
        ),
        appBarTheme: const AppBarTheme(backgroundColor: _surface, elevation: 0),
      ),
      home: SessionListener(
        session: _session,
        child:
            (_isConnected ||
                    (_wasConnected &&
                        _session.current.state == SessionState.reconnecting))
                ? HomeScreen(
                  session: _session,
                  settingsStore: _settingsStore,
                  proService: _proService,
                  onDisconnect: _onDisconnect,
                  onOpenSettings: () {
                    navigatorKey.currentState?.push(
                      MaterialPageRoute(
                        builder:
                            (_) => SettingsScreen(
                              settingsStore: _settingsStore,
                              proService: _proService,
                              purchaseService: _purchaseService,
                            ),
                      ),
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
      routes: {
        '/settings':
            (_) => SettingsScreen(
              settingsStore: _settingsStore,
              proService: _proService,
              purchaseService: _purchaseService,
            ),
      },
    );
  }
}
