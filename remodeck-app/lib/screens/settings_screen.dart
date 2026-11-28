import 'dart:async';
import 'package:flutter/material.dart';
import 'package:remodeck/screens/strings_tmp.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:url_launcher/url_launcher.dart';

const kPrivacyUrl = 'https://remodeck.vercel.app/privacy.html';
const kSupportUrl = 'https://remodeck.vercel.app/';

// TODO: read from package_info_plus if that dependency is ever added.
const kAppVersion = '1.0.0';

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

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  final _nameCtl = TextEditingController();
  String? _nameError;
  bool _nameSaved = false;
  List<PairedMac> _macs = const [];
  StreamSubscription<String>? _purchaseSub;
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
        _nameError = kDeviceNameInvalid;
        _nameSaved = false;
      });
    }
  }

  Future<void> _forget(PairedMac m) async {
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
    if (svc == null) return _toast(kPurchaseUnavailable);
    try {
      await svc.buyPro();
    } catch (_) {
      _toast(kPurchaseFailed);
    }
  }

  Future<void> _restore() async {
    final svc = widget.purchaseService;
    if (svc == null) return _toast(kPurchaseUnavailable);
    try {
      final restored = await svc.restorePurchases();
      if (!restored && !_isPro) _toast(kNothingToRestore);
      if (mounted) setState(() {});
    } catch (_) {
      _toast(kPurchaseFailed);
    }
  }

  bool get _connected => _status.state == SessionState.connected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          kSettings,
          maxLines: 1,
          style: TextStyle(color: _text, fontWeight: FontWeight.bold),
        ),
        iconTheme: const IconThemeData(color: _text),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_connected) ...[
            _header(kConnectedMac),
            _card([
              ListTile(
                title: Text(
                  _status.macName ?? '',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _text),
                ),
              ),
              _divider,
              ListTile(
                title: _label(kDisconnectFromMac, color: const Color(0xFFEF4444)),
                onTap: () {
                  widget.session.disconnect();
                  Navigator.of(context).maybePop();
                },
              ),
            ]),
          ],
          _header(kDisplay),
          _card([_themeRow()]),
          _header(kTrackpadSection),
          _card([_sensitivityRow(), _divider, _hapticsRow()]),
          _header(kThisIphoneName),
          _card([_nameRow()]),
          _header(kPairedPcs),
          _card(_pairedRows()),
          _header(kProSection),
          _card(_proRows()),
          _header(kAbout),
          _card([
            ListTile(
              title: _label(kVersion),
              trailing: const Text(
                kAppVersion,
                style: TextStyle(color: _textMuted),
              ),
            ),
            _divider,
            ListTile(
              title: _label(kPrivacyPolicy),
              onTap: () => widget.openUrl(kPrivacyUrl),
            ),
            _divider,
            ListTile(
              title: _label(kSupport),
              onTap: () => widget.openUrl(kSupportUrl),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _label(String s, {Color color = _text}) => Text(
    s,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(color: color),
  );

  Widget get _divider => const Divider(color: _border, height: 1);

  Widget _header(String title) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _textMuted,
        fontSize: 12,
        letterSpacing: 1,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _card(List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Column(children: children),
  );

  Widget _themeRow() {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: widget.settingsStore.themeMode,
      builder: (_, mode, _) => Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(kThemeSystem, maxLines: 1, softWrap: false),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(kThemeLight, maxLines: 1, softWrap: false),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(kThemeDark, maxLines: 1, softWrap: false),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (s) => widget.settingsStore.setThemeMode(s.first),
          ),
        ),
      ),
    );
  }

  Widget _sensitivityRow() {
    return ValueListenableBuilder<double>(
      valueListenable: widget.settingsStore.sensitivity,
      builder: (_, v, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            SizedBox(width: 48, child: _label(kSensitivity)),
            Expanded(
              child: Slider(
                key: const Key('sensitivity_slider'),
                value: v,
                min: SettingsStore.minSensitivity,
                max: SettingsStore.maxSensitivity,
                activeColor: _primary,
                onChanged: widget.settingsStore.previewSensitivity,
                onChangeEnd: widget.settingsStore.setSensitivity,
              ),
            ),
            SizedBox(
              width: 32,
              child: Text(
                v.toStringAsFixed(1),
                textAlign: TextAlign.right,
                style: const TextStyle(color: _textMuted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hapticsRow() {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.settingsStore.haptics,
      builder: (_, on, _) => ListTile(
        title: _label(kHaptics),
        trailing: Switch(
          key: const Key('haptics_switch'),
          value: on,
          activeColor: _primary,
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
              style: const TextStyle(color: _text),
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
                helperText: _nameSaved ? kSaved : null,
                errorMaxLines: 1,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('device_name_save'),
            onPressed: _saveName,
            child: const Text(kSave, maxLines: 1, softWrap: false),
          ),
        ],
      ),
    );
  }

  List<Widget> _pairedRows() {
    if (_macs.isEmpty) {
      return [ListTile(title: _label(kNoPairedPcs, color: _textMuted))];
    }
    final rows = <Widget>[];
    for (final m in _macs) {
      if (rows.isNotEmpty) rows.add(_divider);
      rows.add(
        ListTile(
          title: _label(m.name),
          trailing: TextButton(
            key: Key('forget_${m.id}'),
            onPressed: () => _forget(m),
            child: const Text(
              kDelete,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
        ),
      );
    }
    return rows;
  }

  List<Widget> _proRows() {
    if (_isPro) {
      return [ListTile(title: _label(kProPurchased))];
    }
    final price = widget.purchaseService?.price ?? kFallbackPrice;
    return [
      ListTile(
        title: _label('$kRemoveAdsPrefix$price'),
        onTap: _buy,
      ),
      _divider,
      ListTile(
        title: _label(kRestorePurchases),
        onTap: _restore,
      ),
    ];
  }
}
