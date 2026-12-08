import 'dart:async';
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/theme.dart';
import 'package:remodeck/widgets/action_bar.dart';
import 'package:remodeck/widgets/clipboard_sheet.dart';
import 'package:remodeck/widgets/connection_indicator.dart';
import 'package:remodeck/widgets/live_keyboard.dart';
import 'package:remodeck/widgets/media_sheet.dart';
import 'package:remodeck/widgets/shortcuts_sheet.dart';
import 'package:remodeck/widgets/trackpad.dart';

/// Trackpad-first control screen: top bar, trackpad, action bar, sheets.
class ControlScreen extends StatefulWidget {
  const ControlScreen({
    super.key,
    required this.session,
    required this.settings,
    required this.onOpenSettings,
    required this.trackpadTouching,
  });

  final RemoteSession session;
  final SettingsStore settings;
  final VoidCallback onOpenSettings;
  final ValueNotifier<bool> trackpadTouching;

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  late SessionStatus _status = widget.session.current;
  final _lastFromMac = ValueNotifier<String?>(null);
  final _mediaPlaying = ValueNotifier(false);
  StreamSubscription<SessionStatus>? _statusSub;
  StreamSubscription<String>? _clipSub;

  /// Live keyboard shown under the trackpad (the trackpad shrinks).
  bool _keyboardOpen = false;

  /// Shortcuts panel shown in the same slot (never together with the keyboard).
  bool _shortcutsOpen = false;

  @override
  void initState() {
    super.initState();
    _statusSub = widget.session.status.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _clipSub = widget.session.clipboardFromMac.listen((t) {
      _lastFromMac.value = t;
    });
  }

  @override
  void dispose() {
    _closeSheet();
    _statusSub?.cancel();
    _clipSub?.cancel();
    _lastFromMac.dispose();
    _mediaPlaying.dispose();
    super.dispose();
  }

  void _send(RemoDeckMessage m) => widget.session.send(m);

  ModalBottomSheetRoute<void>? _sheetRoute;
  NavigatorState? _sheetNavigator;

  void _sheet(WidgetBuilder builder) {
    final navigator = Navigator.of(context);
    final route = ModalBottomSheetRoute<void>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      backgroundColor: RemoDeckColors.of(context).background,
      barrierLabel: AppLocalizations.of(context).closeSheet,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(child: builder(ctx)),
    );
    _sheetRoute = route;
    _sheetNavigator = navigator;
    navigator.push(route);
  }

  /// A sheet must not outlive this screen (e.g. the session dropped back to
  /// the connect screen).
  void _closeSheet() {
    final route = _sheetRoute;
    final nav = _sheetNavigator;
    _sheetRoute = null;
    _sheetNavigator = null;
    if (route == null || nav == null) return;
    scheduleMicrotask(() {
      if (nav.mounted && route.isActive) nav.removeRoute(route);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder:
              (context, box) => Column(
                children: [
                  _topBar(),
                  if (_reconnecting) _reconnectBanner(),
                  if (_status.macPermissionMissing) _banner(),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Trackpad(
                        onMessage: _send,
                        sensitivity: widget.settings.sensitivity,
                        invertScroll: widget.settings.invertScroll,
                        touching: widget.trackpadTouching,
                      ),
                    ),
                  ),
                  if (_keyboardOpen) LiveKeyboard(onMessage: _send),
                  if (_shortcutsOpen)
                    ShortcutsPanel(
                      key: const Key('shortcuts_panel'),
                      os: _status.macOs,
                      onMessage: _send,
                      onClose: () => setState(() => _shortcutsOpen = false),
                      maxHeight: box.maxHeight * 0.45,
                    ),
                  ActionBar(
                    keyboardActive: _keyboardOpen,
                    shortcutsActive: _shortcutsOpen,
                    onKeyboard:
                        () => setState(() {
                          _keyboardOpen = !_keyboardOpen;
                          if (_keyboardOpen) _shortcutsOpen = false;
                        }),
                    onShortcuts:
                        () => setState(() {
                          _shortcutsOpen = !_shortcutsOpen;
                          if (_shortcutsOpen) _keyboardOpen = false;
                        }),
                    onMedia:
                        () => _sheet(
                          (_) => MediaSheet(
                            onMessage: _send,
                            playing: _mediaPlaying,
                          ),
                        ),
                    onClipboard:
                        () => _sheet(
                          (_) => ClipboardSheet(
                            onMessage: _send,
                            lastReceived: _lastFromMac,
                          ),
                        ),
                  ),
                ],
              ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final colors = RemoDeckColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          ConnectionIndicator(status: _status.state),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _status.macName ?? '',
              key: const Key('mac_name'),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            key: const Key('btn_settings'),
            tooltip: AppLocalizations.of(context).settings,
            icon: Icon(Icons.settings, color: colors.textMuted),
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }

  bool get _reconnecting => switch (_status.state) {
    SessionState.connecting ||
    SessionState.reconnecting ||
    SessionState.awaitingApproval => true,
    _ => false,
  };

  /// While the link is being re-established the screen is not a dead end:
  /// show why and let the user go back to the Mac list.
  Widget _reconnectBanner() {
    final colors = RemoDeckColors.of(context);
    final l = AppLocalizations.of(context);
    final f = _status.failure;
    return Container(
      key: const Key('reconnect_banner'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.warning.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync, color: colors.warning, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.reconnectingShort,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                key: const Key('btn_choose_mac'),
                onPressed: widget.session.disconnect,
                child: Text(l.chooseMac, maxLines: 1, softWrap: false),
              ),
            ],
          ),
          if (f != null)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 6),
              child: Text(
                failureMessage(l, f),
                key: const Key('reconnect_reason_body'),
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _banner() {
    final colors = RemoDeckColors.of(context);
    return Container(
      key: const Key('permission_banner'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: colors.warning, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context).accessibilityBanner,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.text, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
