import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/discovery_service.dart';
import '../services/paired_mac_store.dart';
import '../services/remote_session.dart';
import '../services/session_supervisor.dart' show kLocalNetworkExplainedKey;
import 'pairing_screen.dart';
import 'strings_tmp.dart';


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

  Widget _explanation() => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_find, size: 56),
            const SizedBox(height: 24),
            const Text(
              kExplainLocalNetwork,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, height: 1.5),
            ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: _continue,
              child: const Text(kContinue, maxLines: 1, softWrap: false),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _list() {
    final denied = widget.discovery.localNetworkLikelyDenied;
    final connecting =
        _status.state == SessionState.connecting ||
        _status.state == SessionState.reconnecting;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      kNearbyPcs,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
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
            if (connecting)
              ListTile(
                leading: const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: Text(
                  _status.macName ?? kConnecting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  _status.state == SessionState.reconnecting
                      ? kReconnecting
                      : kConnecting,
                  maxLines: 1,
                  softWrap: false,
                ),
                trailing: TextButton(
                  onPressed: widget.session.disconnect,
                  child: const Text(kStop, maxLines: 1, softWrap: false),
                ),
              ),
            Expanded(
              child:
                  denied
                      ? _deniedHint()
                      : _macs.isEmpty
                      ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          kNothingFound,
                          style: TextStyle(
                            color: Color(0xFF64748B),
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
                  child: const Text(
                    kManualConnect,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                kPcAppHint,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deniedHint() => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(kLocalNetworkNeeded, maxLines: 1, softWrap: false),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => widget.openUrl('app-settings:'),
          child: const Text(kOpenSettings, maxLines: 1, softWrap: false),
        ),
      ],
    ),
  );

  Widget _row(DiscoveredMac m) {
    final blocked = m.versionMismatch;
    return ListTile(
      enabled: !blocked,
      leading: const Icon(Icons.desktop_mac),
      title: Text(
        m.endpoint.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        blocked ? kVersionMismatchRow : (m.isPaired ? kPaired : kTapToConnect),
        maxLines: 1,
        softWrap: false,
      ),
      onTap: blocked ? null : () => _connectTo(m.endpoint),
    );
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

  void _submit(String text) {
    final at = DiscoveryService.parseManual(text);
    if (at == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(at);
  }

  @override
  Widget build(BuildContext context) {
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
              _scan ? kCloseScanner : kScanQr,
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
              errorText: _invalid ? kManualInvalid : null,
            ),
            onChanged: (_) {
              if (_invalid) setState(() => _invalid = false);
            },
            onSubmitted: _submit,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _submit(_ctl.text),
            child: const Text(kConnect, maxLines: 1, softWrap: false),
          ),
        ],
      ),
    );
  }
}
