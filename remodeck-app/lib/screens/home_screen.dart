import 'dart:async';
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/widgets/trackpad.dart';
import 'package:remodeck/widgets/keyboard_panel.dart';
import 'package:remodeck/widgets/media_panel.dart';
import 'package:remodeck/widgets/clipboard_panel.dart';
import 'package:remodeck/widgets/connection_indicator.dart';

/// Home screen — main interaction surface with bottom navigation.
class HomeScreen extends StatefulWidget {
  final RemoteSession session;
  final SettingsStore settingsStore;
  final ProService proService;
  final VoidCallback onDisconnect;
  final VoidCallback onOpenSettings;

  const HomeScreen({
    super.key,
    required this.session,
    required this.settingsStore,
    required this.proService,
    required this.onDisconnect,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTab = 0;
  String? _lastClipboardText;
  SessionState _connectionStatus = SessionState.connected;
  StreamSubscription<String>? _messageSub;
  StreamSubscription<SessionStatus>? _statusSub;

  // Design tokens
  static const _background = Color(0xFF0F1117);
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _connectionStatus = widget.session.current.state;

    _messageSub = widget.session.clipboardFromMac.listen((text) {
      setState(() => _lastClipboardText = text);
    });

    _statusSub = widget.session.status.listen((status) {
      setState(() => _connectionStatus = status.state);
      // Don't call onDisconnect here — auto-reconnect handles connection drops.
      // User explicitly disconnects via the ConnectionIndicator button.
    });
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  void _sendMessage(String jsonMessage) {
    widget.session.send(RemoDeckMessage.fromJsonString(jsonMessage));
  }

  List<Widget> _buildTabs() {
    final tabs = <Widget>[
      Trackpad(
        onMessage: _sendMessage,
        sensitivity: widget.settingsStore.sensitivity,
      ),
      KeyboardPanel(onMessage: _sendMessage, isPro: widget.proService.isPro),
      if (widget.proService.isPro) MediaPanel(onMessage: _sendMessage),
      ClipboardPanel(
        onMessage: _sendMessage,
        lastReceivedText: _lastClipboardText,
      ),
    ];
    return tabs;
  }

  List<BottomNavigationBarItem> _buildNavItems() {
    final items = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(
        icon: Icon(Icons.touch_app),
        label: 'Trackpad',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.keyboard),
        label: 'Keyboard',
      ),
      if (widget.proService.isPro)
        const BottomNavigationBarItem(
          icon: Icon(Icons.music_note),
          label: 'Media',
        ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.content_paste),
        label: 'Clipboard',
      ),
    ];
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _buildTabs();
    final navItems = _buildNavItems();
    // Clamp tab index to valid range
    final tabIndex = _currentTab.clamp(0, tabs.length - 1);

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _surface,
        title: const Text(
          'RemoDeck',
          style: TextStyle(
            color: _text,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          ConnectionIndicator(
            status: _connectionStatus,
            onTap: widget.onDisconnect,
          ),
          IconButton(
            icon: const Icon(Icons.settings, color: _textMuted),
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(8),
        child: IndexedStack(index: tabIndex, children: tabs),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: tabIndex,
        onTap: (i) {
          FocusScope.of(context).unfocus();
          setState(() => _currentTab = i);
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: _surface,
        selectedItemColor: _primary,
        unselectedItemColor: _textMuted,
        items: navItems,
      ),
    );
  }
}
