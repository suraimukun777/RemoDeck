import 'package:flutter/foundation.dart' show ValueListenable;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/theme.dart';
import 'package:url_launcher/url_launcher.dart';

const kPrivacyUrl = 'https://remodeck.vercel.app/privacy.html';
const kSupportUrl = 'https://remodeck.vercel.app/';

/// Shown in Settings → About. Single source of truth is `version:` in
/// pubspec.yaml (which also sets CFBundleShortVersionString); this constant
/// mirrors it and test/screens/settings_screen_test.dart fails if they drift.
/// (package_info_plus was not added: a new iOS plugin for one label.)
const kAppVersion = '1.0.2';

Future<void> _launch(String url) async {
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

/// Settings: connection, display, trackpad, device name, paired PCs, Pro, about.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settingsStore,
    required this.proService,
    required this.session,
    required this.paired,
    required this.identity,
    this.purchaseService,
    this.onPairedChanged,
    this.openUrl = _launch,
    this.adPrivacyRequired,
    this.onAdPrivacyOptions,
  });

  final SettingsStore settingsStore;
  final ProService proService;
  final RemoteSession session;
  final PairedMacStore paired;
  final IdentityStore identity;
  final PurchaseGateway? purchaseService;

  /// Called after a paired Mac was forgotten (refreshes discovery).
  final VoidCallback? onPairedChanged;
  final Future<void> Function(String url) openUrl;

  /// Ad consent (UMP): the row to change it shows only while this is true.
  final ValueListenable<bool>? adPrivacyRequired;
  final Future<void> Function()? onAdPrivacyOptions;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  RemoDeckColors get _c => RemoDeckColors.of(context);
  AppLocalizations get _l => AppLocalizations.of(context);

  final _nameCtl = TextEditingController();
  String? _nameError;
  bool _nameSaved = false;
  List<PairedMac> _macs = const [];
  StreamSubscription<PurchaseEvent>? _purchaseSub;
  StreamSubscription<SessionStatus>? _statusSub;
  late SessionStatus _status = widget.session.current;

  bool get _isPro => widget.proService.isPro;

  @override
  void initState() {
    super.initState();
    _purchaseSub = widget.purchaseService?.statusStream.listen((_) {
      if (mounted) setState(() {});
    });
    _statusSub = widget.session.status.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _load();
  }

  Future<void> _load() async {
    final name = await widget.identity.displayName();
    final macs = await widget.paired.all();
    if (!mounted) return;
    setState(() {
      _nameCtl.text = name;
      _macs = macs;
    });
  }

  @override
  void dispose() {
    _purchaseSub?.cancel();
    _statusSub?.cancel();
    _nameCtl.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    try {
      await widget.identity.setDisplayName(_nameCtl.text);
      final saved = await widget.identity.displayName();
      if (!mounted) return;
      setState(() {
        _nameCtl.text = saved;
        _nameError = null;
        _nameSaved = true;
      });
    } on ArgumentError {
      if (!mounted) return;
      setState(() {
        _nameError = _l.deviceNameInvalid;
        _nameSaved = false;
      });
    }
  }

  Future<void> _forget(PairedMac m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dc) => AlertDialog(
            content: Text(
              _l.forgetMacConfirm,
              key: const Key('forget_confirm_body'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dc).pop(false),
                child: Text(_l.cancel, maxLines: 1, softWrap: false),
              ),
              TextButton(
                key: const Key('forget_confirm'),
                onPressed: () => Navigator.of(dc).pop(true),
                child: Text(
                  _l.delete,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(color: _c.error),
                ),
              ),
            ],
          ),
    );
    if (ok != true || !mounted) return;
    await widget.session.forget(m.id);
    widget.onPairedChanged?.call();
    final macs = await widget.paired.all();
    if (mounted) setState(() => _macs = macs);
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m, maxLines: 1)));
  }

  Future<void> _buy() async {
    final svc = widget.purchaseService;
    if (svc == null) return _toast(_l.purchaseUnavailable);
    try {
      await svc.buyPro();
    } catch (_) {
      _toast(_l.purchaseFailed);
    }
  }

  Future<void> _restore() async {
    final svc = widget.purchaseService;
    if (svc == null) return _toast(_l.purchaseUnavailable);
    try {
      final restored = await svc.restorePurchases();
      if (!restored && !_isPro) _toast(_l.nothingToRestore);
      if (mounted) setState(() {});
    } catch (_) {
      _toast(_l.purchaseFailed);
    }
  }

  /// Connected, or (re)connecting to a Mac: the disconnect row is the way
  /// out of a reconnect loop.
  bool get _connected => switch (_status.state) {
    SessionState.connected ||
    SessionState.connecting ||
    SessionState.reconnecting ||
    SessionState.awaitingApproval => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _l.settings,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: _c.text, fontWeight: FontWeight.bold),
        ),
        iconTheme: IconThemeData(color: _c.text),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_connected) ...[
            _header(_l.connectedMac),
            _card([
              ListTile(
                title: Text(
                  _status.macName ?? '',
                  key: const Key('settings_mac_name'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _c.text),
                ),
              ),
              _divider,
              ListTile(
                title: _label(_l.disconnectFromMac, color: _c.error),
                onTap: () {
                  widget.session.disconnect();
                  Navigator.of(context).maybePop();
                },
              ),
            ]),
          ],
          _header(_l.display),
          _card([_themeRow()]),
          _header(_l.trackpad),
          _card([
            _sensitivityRow(),
            _divider,
            _invertScrollRow(),
            _divider,
            _hapticsRow(),
          ]),
          _header(_l.thisIphoneName),
          _card([_nameRow()]),
          _header(_l.pairedPcs),
          _card(_pairedRows()),
          _header('RemoDeck Pro'),
          _card(_proRows()),
          _header(_l.about),
          _card([
            ListTile(
              title: _label(_l.version),
              trailing: Text(
                kAppVersion,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(color: _c.textMuted),
              ),
            ),
            _divider,
            ListTile(
              title: _label(_l.privacyPolicy),
              onTap: () => widget.openUrl(kPrivacyUrl),
            ),
            if (widget.adPrivacyRequired != null &&
                widget.onAdPrivacyOptions != null)
              ValueListenableBuilder<bool>(
                valueListenable: widget.adPrivacyRequired!,
                builder:
                    (context, required, _) =>
                        required
                            ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _divider,
                                ListTile(
                                  title: _label(_l.adPrivacySettings),
                                  onTap: widget.onAdPrivacyOptions,
                                ),
                              ],
                            )
                            : const SizedBox.shrink(),
              ),
            _divider,
            ListTile(
              title: _label(_l.support),
              onTap: () => widget.openUrl(kSupportUrl),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _label(String s, {Color? color, Key? key}) => Text(
    s,
    key: key,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(color: color ?? _c.text),
  );

  Widget get _divider => Divider(color: _c.border, height: 1);

  Widget _header(String title) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: _c.textMuted,
        fontSize: 12,
        letterSpacing: 1,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _card(List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: _c.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _c.border),
    ),
    child: Column(children: children),
  );

  Widget _themeRow() {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: widget.settingsStore.themeMode,
      builder:
          (_, mode, _) => Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text(_l.themeSystem, maxLines: 1, softWrap: false),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text(_l.themeLight, maxLines: 1, softWrap: false),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text(_l.themeDark, maxLines: 1, softWrap: false),
                  ),
                ],
                selected: {mode},
                onSelectionChanged:
                    (s) => widget.settingsStore.setThemeMode(s.first),
              ),
            ),
          ),
    );
  }

  Widget _sensitivityRow() {
    return ValueListenableBuilder<double>(
      valueListenable: widget.settingsStore.sensitivity,
      builder:
          (_, v, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                _label(_l.sensitivity),
                const SizedBox(width: 8),
                Expanded(
                  child: Slider(
                    key: const Key('sensitivity_slider'),
                    value: v,
                    min: SettingsStore.minSensitivity,
                    max: SettingsStore.maxSensitivity,
                    activeColor: _c.primary,
                    onChanged: widget.settingsStore.previewSensitivity,
                    onChangeEnd: widget.settingsStore.setSensitivity,
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: Text(
                    v.toStringAsFixed(1),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(color: _c.textMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _invertScrollRow() {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.settingsStore.invertScroll,
      builder:
          (_, on, _) => ListTile(
            title: _label(_l.invertScroll),
            trailing: Switch(
              key: const Key('invert_scroll_switch'),
              value: on,
              activeColor: _c.primary,
              onChanged: widget.settingsStore.setInvertScroll,
            ),
          ),
    );
  }

  Widget _hapticsRow() {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.settingsStore.haptics,
      builder:
          (_, on, _) => ListTile(
            title: _label(_l.haptics),
            trailing: Switch(
              key: const Key('haptics_switch'),
              value: on,
              activeColor: _c.primary,
              onChanged: widget.settingsStore.setHaptics,
            ),
          ),
    );
  }

  Widget _nameRow() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              key: const Key('device_name_field'),
              controller: _nameCtl,
              maxLines: 1,
              style: TextStyle(color: _c.text),
              onChanged: (_) {
                if (_nameError != null || _nameSaved) {
                  setState(() {
                    _nameError = null;
                    _nameSaved = false;
                  });
                }
              },
              decoration: InputDecoration(
                isDense: true,
                errorText: _nameError,
                helperText: _nameSaved ? _l.saved : null,
                helperMaxLines: 1,
                errorMaxLines: 1,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('device_name_save'),
            onPressed: _saveName,
            child: Text(_l.save, maxLines: 1, softWrap: false),
          ),
        ],
      ),
    );
  }

  List<Widget> _pairedRows() {
    if (_macs.isEmpty) {
      return [ListTile(title: _label(_l.noPairedPcs, color: _c.textMuted))];
    }
    final rows = <Widget>[];
    for (final m in _macs) {
      if (rows.isNotEmpty) rows.add(_divider);
      rows.add(
        ListTile(
          title: _label(m.name, key: const Key('paired_mac_name')),
          trailing: TextButton(
            key: Key('forget_${m.id}'),
            onPressed: () => _forget(m),
            child: Text(
              _l.delete,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(color: _c.error),
            ),
          ),
        ),
      );
    }
    return rows;
  }

  List<Widget> _proRows() {
    if (_isPro) {
      return [ListTile(title: _label(_l.proPurchased))];
    }
    final price = widget.purchaseService?.price;
    return [
      ListTile(
        title: _label(
          price == null ? _l.removeAdsNoPrice : _l.removeAds(price),
        ),
        onTap: _buy,
      ),
      _divider,
      ListTile(title: _label(_l.restorePurchases), onTap: _restore),
    ];
  }
}
