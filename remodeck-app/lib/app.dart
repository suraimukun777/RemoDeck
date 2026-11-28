import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/services/websocket_service.dart';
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
  late final WebSocketService _wsService;
  late final ConnectionStore _connectionStore;
  late final SettingsStore _settingsStore;
  late final ProService _proService;
  PurchaseService? _purchaseService;
  AdService? _adService;
  StreamSubscription<void>? _timerSub;

  bool _isConnected = false;
  bool _showingPinDialog = false;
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
    _wsService = WebSocketService();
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
            ScaffoldMessenger.of(ctx).showSnackBar(
              SnackBar(content: Text(status)),
            );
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

    // Listen for auth_required messages to show PIN dialog
    _wsService.messageStream.listen(_handleServerMessage);

    // Listen for connection status changes
    _wsService.statusStream.listen((status) {
      if (status == ConnectionStatus.connected && !_isConnected) {
        setState(() => _isConnected = true);
        // Start the 15-minute usage timer on first connection (non-Pro only)
        if (!_proService.isPro && !_usageTimerStarted) {
          _usageTimerStarted = true;
          _adService?.startUsageTimer();
        }
      } else if (status == ConnectionStatus.disconnected && _isConnected) {
        // Connection dropped — stay on HomeScreen, show reconnecting state
        // Don't go back to ConnectScreen (auto-reconnect will handle it)
        setState(() {});
      }
    });
  }

  void _handleServerMessage(serverMsg) {
    if (serverMsg.type == 'auth_required') {
      _showPinDialog();
    } else if (serverMsg.type == 'error') {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(serverMsg.error ?? 'Connection error'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _showPinDialog() async {
    // Prevent showing multiple PIN dialogs
    if (_showingPinDialog) return;
    _showingPinDialog = true;

    final context = navigatorKey.currentContext;
    if (context == null) {
      _showingPinDialog = false;
      return;
    }
    final pin = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PinDialog(),
    );
    _showingPinDialog = false;

    if (pin != null && pin.length == 4) {
      _wsService.authenticate(pin);
    } else {
      _wsService.disconnect();
      setState(() => _isConnected = false);
    }
  }

  void _onConnect(String url) async {
    await _connectionStore.saveConnection(url);
    _wsService.connect(url);
  }

  void _onDisconnect() {
    _wsService.disconnect();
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
      builder: (dialogContext) => PopScope(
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
    _wsService.dispose();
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
        appBarTheme: const AppBarTheme(
          backgroundColor: _surface,
          elevation: 0,
        ),
      ),
      home: _isConnected
          ? HomeScreen(
              wsService: _wsService,
              settingsStore: _settingsStore,
              proService: _proService,
              onDisconnect: _onDisconnect,
              onOpenSettings: () {
                navigatorKey.currentState?.push(
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(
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
        '/settings': (_) => SettingsScreen(
              settingsStore: _settingsStore,
              proService: _proService,
              purchaseService: _purchaseService,
            ),
      },
    );
  }
}
