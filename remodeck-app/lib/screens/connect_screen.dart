import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/discovery_service.dart';
import '../services/paired_mac_store.dart';
import '../services/remote_session.dart';
import '../services/session_supervisor.dart' show kLocalNetworkExplainedKey;
import '../l10n/messages.dart';
import '../theme.dart';
import '../widgets/swipe_to_delete.dart';
import 'pairing_screen.dart';

/// Example shown in the manual-entry field (not translated).
const kManualHint = '192.168.1.100:8765';

Future<void> _launchUrl(String url) async {
  await launchUrl(Uri.parse(url));
}

/// The pre-connection flow: local-network explanation, the nearby Mac list,
/// manual entry, and the pairing waiting screen.
class ConnectFlow extends StatefulWidget {
  const ConnectFlow({
    super.key,
    required this.session,
    required this.discovery,
    required this.paired,
    required this.prefs,
    this.openUrl = _launchUrl,
  });

  final RemoteSession session;
  final DiscoveryService discovery;
  final PairedMacStore paired;
  final SharedPreferences prefs;
  final Future<void> Function(String url) openUrl;

  @override
  State<ConnectFlow> createState() => _ConnectFlowState();
}

class _ConnectFlowState extends State<ConnectFlow> {
  late bool _explained;
  List<DiscoveredMac> _macs = const [];
  late SessionStatus _status;
  bool _pairing = false;
  StreamSubscription<List<DiscoveredMac>>? _macSub;
  StreamSubscription<SessionStatus>? _statusSub;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _explained = widget.prefs.getBool(kLocalNetworkExplainedKey) ?? false;
    _status = widget.session.current;
    _statusSub = widget.session.status.listen(_onStatus);
    _macSub = widget.discovery.macs.listen((m) {
      if (mounted) setState(() => _macs = m);
    });
    if (_explained) _startDiscovery();
  }

  void _startDiscovery() {
    widget.discovery.start();
    widget.discovery.refresh();
    // localNetworkLikelyDenied depends on elapsed time: re-evaluate once.
    _poll?.cancel();
    _poll = Timer(widget.discovery.denyAfter + const Duration(seconds: 1), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _macSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  void _onStatus(SessionStatus s) {
    if (!mounted) return;
    setState(() {
      _status = s;
      if (s.state != SessionState.connecting &&
          s.state != SessionState.awaitingApproval) {
        _pairing = false;
      }
    });
    if (s.state == SessionState.connected) {
      widget.discovery.refresh(); // isPaired may have changed
    }
  }

  Future<void> _continue() async {
    await widget.prefs.setBool(kLocalNetworkExplainedKey, true);
    if (!mounted) return;
    setState(() => _explained = true);
    _startDiscovery();
  }

  Future<void> _connectTo(MacEndpoint at) async {
    PairedMac? known;
    try {
      final id = at.id;
      if (id != null) known = await widget.paired.byId(id);
    } on FormatException {
      known = null;
    }
    if (!mounted) return;
    if (known != null) {
      widget.session.resume(known, at);
    } else {
      setState(() => _pairing = true);
      widget.session.pair(at);
    }
  }

  Future<void> _manual() async {
    final at = await showModalBottomSheet<MacEndpoint>(
      context: context,
      isScrollControlled: true,
      barrierLabel: AppLocalizations.of(context).closeSheet,
      builder: (_) => const _ManualSheet(),
    );
    if (at != null) _connectTo(at);
  }

  @override
  Widget build(BuildContext context) {
    if (!_explained) return _explanation();
    if (_pairing) {
      return PairingScreen(
        macName: _status.macName,
        sas: _status.sas,
        onCancel: widget.session.disconnect,
      );
    }
    return _list();
  }

  Widget _explanation() {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.wifi_find, size: 56),
              const SizedBox(height: 24),
              Text(
                l.explainLocalNetwork,
                key: const Key('explain_body'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _continue,
                child: Text(l.continueButton, maxLines: 1, softWrap: false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list() {
    final l = AppLocalizations.of(context);
    final colors = RemoDeckColors.of(context);
    final denied = widget.discovery.localNetworkLikelyDenied;
    final connecting = _connecting;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.nearbyPcs,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (!denied)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            // A Mac that is not in the list (e.g. manual address, or not
            // rediscovered yet) gets its own status row; a listed Mac shows
            // the status in its own row.
            if (connecting && !_macs.any(_isConnectingTo))
              ListTile(
                leading: const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: Text(
                  _status.macName ?? l.connecting,
                  key: const Key('connecting_mac_name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  _status.state == SessionState.reconnecting
                      ? l.reconnecting
                      : l.connecting,
                  maxLines: 1,
                  softWrap: false,
                ),
                trailing: TextButton(
                  onPressed: widget.session.disconnect,
                  child: Text(l.stop, maxLines: 1, softWrap: false),
                ),
              ),
            Expanded(
              child:
                  denied
                      ? _deniedHint()
                      : _macs.isEmpty
                      ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l.nothingFound,
                          key: const Key('nothing_found_body'),
                          style: TextStyle(
                            color: colors.textMuted,
                            height: 1.5,
                          ),
                        ),
                      )
                      : ListView(children: [for (final m in _macs) _row(m)]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _manual,
                  child: Text(l.manualConnect, maxLines: 1, softWrap: false),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                l.pcAppHint,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deniedHint() {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(l.localNetworkNeeded, maxLines: 1, softWrap: false),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => widget.openUrl('app-settings:'),
            child: Text(l.openSettings, maxLines: 1, softWrap: false),
          ),
        ],
      ),
    );
  }

  bool get _connecting =>
      _status.state == SessionState.connecting ||
      _status.state == SessionState.reconnecting;

  /// Whether [m] is the Mac the session is connecting to.
  bool _isConnectingTo(DiscoveredMac m) {
    if (!_connecting) return false;
    final id = _status.macId;
    if (id != null) return m.endpoint.id == id;
    return _status.macName != null && m.endpoint.name == _status.macName;
  }

  Widget _row(DiscoveredMac m) {
    final l = AppLocalizations.of(context);
    if (_isConnectingTo(m)) {
      return ListTile(
        key: const Key('mac_row_connecting'),
        leading: const SizedBox(
          width: 24,
          height: 24,
          child: Padding(
            padding: EdgeInsets.all(3),
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        title: Text(
          m.endpoint.name,
          key: const Key('mac_row_name'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          _status.state == SessionState.reconnecting
              ? l.reconnecting
              : l.connecting,
          maxLines: 1,
          softWrap: false,
        ),
        trailing: TextButton(
          onPressed: widget.session.disconnect,
          child: Text(l.stop, maxLines: 1, softWrap: false),
        ),
      );
    }
    final blocked = m.versionMismatch;
    final tile = ListTile(
      enabled: !blocked,
      leading: const Icon(Icons.desktop_mac),
      title: Text(
        m.endpoint.name,
        key: const Key('mac_row_name'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        blocked
            ? l.versionMismatchRow
            : (m.isPaired ? l.paired : l.tapToConnect),
        maxLines: 1,
        softWrap: false,
      ),
      onTap: blocked ? null : () => _connectTo(m.endpoint),
    );
    final id = m.endpoint.id;
    if (!m.isPaired || id == null) return tile;
    return SwipeToDelete(
      key: ValueKey('swipe_$id'),
      buttonKey: Key('delete_mac_$id'),
      label: l.delete,
      onDelete: () => _forget(id),
      child: tile,
    );
  }

  /// Swipe-to-delete on a paired row: forget the pairing (the next connect
  /// asks for approval on the Mac again).
  Future<void> _forget(String id) async {
    await widget.session.forget(id);
    widget.discovery.refresh();
  }
}

class _ManualSheet extends StatefulWidget {
  const _ManualSheet();

  @override
  State<_ManualSheet> createState() => _ManualSheetState();
}

class _ManualSheetState extends State<_ManualSheet> {
  final _ctl = TextEditingController();
  bool _scan = false;
  bool _invalid = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  /// Set once a valid address was submitted: the scanner keeps reporting the
  /// same QR code until the sheet is gone, and a second pop would close the
  /// screen underneath.
  bool _done = false;

  void _submit(String text) {
    if (_done) return;
    final at = DiscoveryService.parseManual(text);
    if (at == null) {
      setState(() => _invalid = true);
      return;
    }
    _done = true;
    Navigator.of(context).pop(at);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_scan)
            SizedBox(
              height: 200,
              child: MobileScanner(
                onDetect: (c) {
                  final v = c.barcodes.firstOrNull?.rawValue;
                  if (v != null) _submit(v);
                },
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _scan = !_scan),
            icon: Icon(_scan ? Icons.close : Icons.qr_code_scanner),
            label: Text(
              _scan ? l.closeScanner : l.scanQr,
              maxLines: 1,
              softWrap: false,
            ),
          ),
          TextField(
            controller: _ctl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              hintText: kManualHint,
              hintMaxLines: 1,
              errorText: _invalid ? l.manualInvalid : null,
              errorMaxLines: 1,
            ),
            onChanged: (_) {
              if (_invalid) setState(() => _invalid = false);
            },
            onSubmitted: _submit,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _submit(_ctl.text),
            child: Text(l.connect, maxLines: 1, softWrap: false),
          ),
        ],
      ),
    );
  }
}
