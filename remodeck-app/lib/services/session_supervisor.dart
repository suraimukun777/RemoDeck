import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'discovery_service.dart';
import 'paired_mac_store.dart';
import 'remote_session.dart';

const kLocalNetworkExplainedKey = 'local_network_explained';

/// App-level policy around [RemoteSession]: resume the last used Mac at
/// launch, and follow a paired Mac that is rediscovered at a new endpoint
/// while we are reconnecting.
class SessionSupervisor {
  SessionSupervisor({
    required this.session,
    required this.discovery,
    required this.paired,
    required this.prefs,
    this.launchWait = const Duration(seconds: 3),
  });

  final RemoteSession session;
  final DiscoveryService discovery;
  final PairedMacStore paired;
  final SharedPreferences prefs;
  final Duration launchWait;

  StreamSubscription<List<DiscoveredMac>>? _macSub;
  StreamSubscription<SessionStatus>? _statusSub;

  /// Endpoint the session is currently trying (null: unknown, derive from the
  /// paired record's last host/port).
  MacEndpoint? _currentAt;

  /// Endpoint to fall back to when a followed endpoint turns out to be a
  /// different Mac (macIdentityChanged).
  MacEndpoint? _previousAt;
  PairedMac? _followedMac;
  final _rejected = <String>{};
  bool _following = false;

  bool get explained => prefs.getBool(kLocalNetworkExplainedKey) ?? false;

  static String _k(MacEndpoint e) => '${e.host}:${e.port}';
  static bool _same(MacEndpoint a, MacEndpoint b) =>
      a.host == b.host && a.port == b.port;

  void start() {
    _macSub ??= discovery.macs.listen(_onDiscovered);
    _statusSub ??= session.status.listen(_onStatus);
  }

  void dispose() {
    _macSub?.cancel();
    _statusSub?.cancel();
  }

  /// Resume the last used Mac, preferring its discovered endpoint over the
  /// last known host/port. Does nothing before the local-network explanation
  /// was shown (browsing would trigger the unexplained system prompt).
  Future<void> launchResume() async {
    if (!explained) return;
    try {
      final id = await paired.lastUsedId();
      final mac = id == null ? null : await paired.byId(id);
      if (mac == null) return;
      final found = discovery.macs
          .map(
            (l) =>
                l.where((m) => m.endpoint.id == mac.id).firstOrNull?.endpoint,
          )
          .firstWhere((e) => e != null)
          .timeout(launchWait)
          .then<MacEndpoint?>((e) => e)
          .catchError((_) => null);
      await discovery.start(); // idempotent
      discovery.refresh();
      var at = await found;
      if (at == null && mac.lastHost != null && mac.lastPort != null) {
        at = MacEndpoint(
          name: mac.name,
          host: mac.lastHost!,
          port: mac.lastPort!,
          id: mac.id,
        );
      }
      if (at == null) return;
      if (session.current.state == SessionState.idle) {
        _currentAt = at;
        session.resume(mac, at);
      }
    } catch (_) {
      // Launch resume is best effort.
    }
  }

  void _onStatus(SessionStatus s) {
    if (s.state == SessionState.connected) {
      _previousAt = null;
      _followedMac = null;
      _following = false;
      _rejected.clear();
      return;
    }
    if (s.state == SessionState.idle) {
      _currentAt = null;
      _previousAt = null;
      _followedMac = null;
      _following = false;
      _rejected.clear();
      return;
    }
    // The followed endpoint is a different Mac: go back, never retry it.
    if (s.failure == SessionFailure.macIdentityChanged &&
        _following &&
        _previousAt != null &&
        _followedMac != null) {
      final bad = _currentAt;
      if (bad != null) _rejected.add(_k(bad));
      final back = _previousAt!;
      final mac = _followedMac!;
      _currentAt = back;
      _previousAt = null;
      _following = false;
      session.resume(mac, back);
    }
  }

  /// A Mac that restarted may be advertised at a new address/port. Follow it
  /// only if the current target has already failed once, the Mac is not busy,
  /// and the endpoint is new and not previously rejected.
  Future<void> _onDiscovered(List<DiscoveredMac> macs) async {
    final cur = session.current;
    if (cur.state != SessionState.reconnecting ||
        cur.macId == null ||
        cur.busyHolder != null ||
        cur.failure == null ||
        cur.failure == SessionFailure.macIdentityChanged) {
      return;
    }
    final e =
        macs.where((m) => m.endpoint.id == cur.macId).firstOrNull?.endpoint;
    if (e == null || _rejected.contains(_k(e))) return;
    PairedMac? mac;
    try {
      mac = await paired.byId(cur.macId!);
    } on FormatException {
      return;
    }
    if (mac == null) return;
    final now = session.current;
    if (now.state != SessionState.reconnecting ||
        now.busyHolder != null ||
        now.failure == null) {
      return;
    }
    final at =
        _currentAt ??
        (mac.lastHost != null && mac.lastPort != null
            ? MacEndpoint(
              name: mac.name,
              host: mac.lastHost!,
              port: mac.lastPort!,
              id: mac.id,
            )
            : null);
    if (at != null && _same(at, e)) return;
    _previousAt = at;
    _followedMac = mac;
    _following = at != null;
    _currentAt = e;
    session.resume(mac, e);
  }
}
