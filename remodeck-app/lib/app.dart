import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/connection_store.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/ad_service.dart';
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/home_screen.dart';
import 'package:remodeck/screens/settings_screen.dart';
import 'package:remodeck/widgets/usage_timer_dialog.dart';

/// Root app widget — manages service initialization and navigation.
class RemoDeckApp extends StatefulWidget {
  final SharedPreferences prefs;

  const RemoDeckApp({super.key, required this.prefs});

  @override
  State<RemoDeckApp> createState() => _RemoDeckAppState();
}

class _RemoDeckAppState extends State<RemoDeckApp> {
  // Single shared instances (IdentityStore / PairedMacStore serialize per
  // instance).
  static final _kv = FlutterSecureKV();
  final _identity = IdentityStore(_kv);
  final _pairedMacs = PairedMacStore(_kv);
  late final RemoteSession _session;
  StreamSubscription<SessionStatus>? _sessionSub;
  SessionStatus _lastStatus = SessionStatus.idle;
  bool _busyDialogShowing = false;
  late final ConnectionStore _connectionStore;
  late final SettingsStore _settingsStore;
  late final ProService _proService;
  PurchaseService? _purchaseService;
  AdService? _adService;
  StreamSubscription<void>? _timerSub;

  bool _isConnected = false;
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
    _connectionStore = ConnectionStore(widget.prefs);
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
  }

  /// Interim adapter until Task 5 (pairing screen / connect list) and Task 6
  /// (control screen) replace this.
  void _onSessionStatus(SessionStatus status) {
    final prev = _lastStatus;
    _lastStatus = status;
    final ctx = navigatorKey.currentContext;
    if (status.state == SessionState.connected && !_isConnected) {
      setState(() => _isConnected = true);
      // Start the 15-minute usage timer on first connection (non-Pro only)
      if (!_proService.isPro && !_usageTimerStarted) {
        _usageTimerStarted = true;
        _adService?.startUsageTimer();
      }
    } else if ((status.state == SessionState.failed ||
            status.state == SessionState.idle) &&
        _isConnected) {
      setState(() => _isConnected = false);
    }
    if (ctx == null) return;
    if (status.sas != null && status.sas != prev.sas) {
      final c = status.sas!;
      _snack(
        ctx,
        'Approve on your Mac: ${c.substring(0, 3)} ${c.substring(3)}',
      );
    }
    if (status.failure != null &&
        status.failure != prev.failure &&
        status.state != SessionState.connected) {
      _snack(ctx, 'Connection: ${status.failure!.name}', error: true);
    }
    if (status.busyHolder != null && prev.busyHolder == null) {
      _showBusyDialog(ctx, status.busyHolder!);
    }
  }

  void _snack(BuildContext ctx, String text, {bool error = false}) {
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? const Color(0xFFEF4444) : null,
      ),
    );
  }

  Future<void> _showBusyDialog(BuildContext ctx, String holder) async {
    if (_busyDialogShowing) return;
    _busyDialogShowing = true;
    final take = await showDialog<bool>(
      context: ctx,
      builder:
          (dialogContext) => AlertDialog(
            content: Text('$holder is in use. Switch to this iPhone?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Switch'),
              ),
            ],
          ),
    );
    _busyDialogShowing = false;
    if (take == true) {
      _session.takeover();
    } else {
      _session.disconnect();
    }
  }

  /// Interim: a manual / QR / history URL. A Mac already paired at that id
  /// (or host:port) is resumed, otherwise a new pairing starts.
  void _onConnect(String url) async {
    await _connectionStore.saveConnection(url);
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty || !uri.hasPort) return;
    final id = uri.queryParameters['id'];
    final at = MacEndpoint(
      name: uri.host,
      host: uri.host,
      port: uri.port,
      id: id,
    );
    PairedMac? known;
    try {
      for (final m in await _pairedMacs.all()) {
        if ((id != null && m.id == id) ||
            (id == null && m.lastHost == at.host && m.lastPort == at.port)) {
          known = m;
          break;
        }
      }
    } on FormatException {
      known = null;
    }
    if (known != null) {
      _session.resume(known, at);
    } else {
      _session.pair(at);
    }
  }

  void _onDisconnect() {
    _session.disconnect();
    setState(() => _isConnected = false);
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
      home:
          _isConnected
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
              : ConnectScreen(
                connectionStore: _connectionStore,
                proService: _proService,
                onConnect: _onConnect,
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
