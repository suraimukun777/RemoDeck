import 'dart:async';

import 'package:bonsoir/bonsoir.dart';

import 'paired_mac_store.dart';

final _idRe = RegExp(r'^[0-9a-f]{16}$');

/// Returns [raw] if it is a valid mac id (16 lowercase hex chars), else null.
String? validMacId(String? raw) =>
    raw != null && _idRe.hasMatch(raw) ? raw : null;

class MacEndpoint {
  const MacEndpoint({
    required this.name,
    required this.host,
    required this.port,
    this.id,
    this.txtVersion,
  });

  final String name;
  final String host;
  final int port;

  /// Validated mac id, or null if absent/invalid.
  final String? id;

  /// Raw TXT `v` value, or null if absent.
  final String? txtVersion;

  /// WebSocket URI. IPv6 hosts are bracketed by [Uri]; a trailing dot on a
  /// hostname (`mac.local.`) is stripped.
  Uri get wsUri {
    var h = host;
    if (!h.contains(':') && h.endsWith('.')) h = h.substring(0, h.length - 1);
    return Uri(scheme: 'ws', host: h, port: port);
  }
}

abstract class BonjourBrowser {
  Stream<MacEndpoint> get found;

  /// Service name that disappeared.
  Stream<String> get lost;

  /// Errors reported by the platform browser.
  Stream<Object> get errors;
  Future<void> start();
  Future<void> stop();
}

class DiscoveredMac {
  const DiscoveredMac({required this.endpoint, required this.isPaired});

  final MacEndpoint endpoint;
  final bool isPaired;

  /// TXT `v` is present and not "1": the Mac app speaks another protocol.
  bool get versionMismatch =>
      endpoint.txtVersion != null && endpoint.txtVersion != '1';
}

/// Thin adapter over bonsoir. All logic lives in [DiscoveryService].
class BonsoirBrowser implements BonjourBrowser {
  static const serviceType = '_remodeck._tcp';

  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _sub;
  final _found = StreamController<MacEndpoint>.broadcast();
  final _lost = StreamController<String>.broadcast();
  final _errors = StreamController<Object>.broadcast();

  @override
  Stream<MacEndpoint> get found => _found.stream;
  @override
  Stream<String> get lost => _lost.stream;
  @override
  Stream<Object> get errors => _errors.stream;

  @override
  Future<void> start() async {
    if (_discovery != null) return;
    final d = BonsoirDiscovery(type: serviceType);
    _discovery = d;
    try {
      await d.ready;
      _sub = d.eventStream?.listen(_onEvent, onError: _errors.add);
      await d.start();
    } catch (e) {
      await _sub?.cancel();
      _sub = null;
      _discovery = null;
      _errors.add(e);
    }
  }

  void _onEvent(BonsoirDiscoveryEvent e) {
    final s = e.service;
    final d = _discovery;
    if (s == null || d == null) return;
    switch (e.type) {
      case BonsoirDiscoveryEventType.discoveryServiceFound:
        s.resolve(d.serviceResolver).catchError(_errors.add);
      case BonsoirDiscoveryEventType.discoveryServiceResolved:
        if (s is ResolvedBonsoirService && s.host != null) {
          _found.add(
            MacEndpoint(
              name: s.name,
              host: s.host!,
              port: s.port,
              id: validMacId(s.attributes['id']),
              txtVersion: s.attributes['v'],
            ),
          );
        }
      case BonsoirDiscoveryEventType.discoveryServiceResolveFailed:
        _errors.add('resolve failed: ${s.name}');
      case BonsoirDiscoveryEventType.discoveryServiceLost:
        _lost.add(s.name);
      default:
        break;
    }
  }

  @override
  Future<void> stop() async {
    final d = _discovery;
    _discovery = null;
    await _sub?.cancel();
    _sub = null;
    await d?.stop();
  }
}

class DiscoveryService {
  DiscoveryService(
    this._browser,
    this._paired, {
    DateTime Function()? now,
    this.denyAfter = const Duration(seconds: 5),
  }) : _now = now ?? DateTime.now;

  final BonjourBrowser _browser;
  final PairedMacStore _paired;
  final DateTime Function() _now;
  final Duration denyAfter;

  final _entries = <String, MacEndpoint>{};
  final _nameKey = <String, String>{};
  final _out = StreamController<List<DiscoveredMac>>.broadcast();
  final _errs = StreamController<Object>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];
  DateTime? _startedAt;
  bool _errorSeen = false;
  bool _anyFound = false;
  Future<void> _tail = Future.value();

  Stream<List<DiscoveredMac>> get macs => _out.stream;

  /// Non-fatal errors (e.g. paired-store lookup failures).
  Stream<Object> get errors => _errs.stream;

  /// Re-emits the current list (e.g. so isPaired updates after pairing).
  void refresh() => _emit();

  Future<void> dispose() async {
    await stop();
    await _out.close();
    await _errs.close();
  }

  /// iOS does not report a denied Local Network permission, so infer it:
  /// nothing found [denyAfter] after start, and the browser reported an error.
  bool get localNetworkLikelyDenied {
    final s = _startedAt;
    return s != null &&
        _errorSeen &&
        !_anyFound &&
        _now().difference(s) >= denyAfter;
  }

  static String _key(MacEndpoint e) => e.id ?? '${e.name}|${e.host}';

  Future<void> start() async {
    if (_startedAt != null) return;
    _startedAt = _now();
    _subs
      ..add(_browser.found.listen(_onFound))
      ..add(_browser.lost.listen(_onLost))
      ..add(
        _browser.errors.listen((_) {
          _errorSeen = true;
        }),
      );
    await _browser.start();
  }

  Future<void> stop() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _startedAt = null;
    _entries.clear();
    _nameKey.clear();
    _anyFound = false;
    _errorSeen = false;
    await _browser.stop();
  }

  void _onFound(MacEndpoint e) {
    _anyFound = true;
    final k = _key(e);
    _entries[k] = e; // latest host/port wins
    _nameKey[e.name] = k;
    _emit();
  }

  void _onLost(String name) {
    final k = _nameKey.remove(name);
    if (k != null) _entries.remove(k);
    _emit();
  }

  void _emit() {
    _tail = _tail.then((_) async {
      Set<String> ids;
      try {
        ids = {for (final m in await _paired.all()) m.id};
      } catch (e) {
        ids = {};
        if (!_errs.isClosed) _errs.add(e);
      }
      if (_out.isClosed) return;
      _out.add([
        for (final e in _entries.values)
          DiscoveredMac(
            endpoint: e,
            isPaired: e.id != null && ids.contains(e.id),
          ),
      ]);
    });
  }

  /// Parses `remodeck://host:port?id=x`, `host:port` and `[v6]:port`.
  /// Port is required (1..65535). Returns null for anything else.
  static MacEndpoint? parseManual(String input) {
    final s = input.trim();
    if (s.isEmpty) return null;
    try {
      return _parse(s);
    } catch (_) {
      return null;
    }
  }

  static MacEndpoint? _parse(String s) {
    String hostPort = s;
    String? id;
    if (s.startsWith('remodeck://')) {
      final rest = s.substring('remodeck://'.length);
      final q = rest.indexOf('?');
      hostPort = q < 0 ? rest : rest.substring(0, q);
      if (q >= 0) {
        final params = Uri.splitQueryString(rest.substring(q + 1));
        id = validMacId(params['id']);
      }
      if (hostPort.endsWith('/')) {
        hostPort = hostPort.substring(0, hostPort.length - 1);
      }
    } else if (s.contains('://') || s.contains('?') || s.contains('/')) {
      return null;
    }

    String host;
    String portStr;
    if (hostPort.startsWith('[')) {
      final m = RegExp(
        r'^\[([0-9A-Fa-f:.%a-zA-Z0-9]+)\]:(\d+)$',
      ).firstMatch(hostPort);
      if (m == null || !m.group(1)!.contains(':')) return null;
      host = m.group(1)!;
      portStr = m.group(2)!;
    } else {
      final m = RegExp(
        r'^([A-Za-z0-9]([A-Za-z0-9.\-]*[A-Za-z0-9])?):(\d+)$',
      ).firstMatch(hostPort);
      if (m == null) return null;
      host = m.group(1)!;
      portStr = m.group(3)!;
    }
    final port = int.tryParse(portStr);
    if (port == null || port < 1 || port > 65535) return null;
    return MacEndpoint(name: host, host: host, port: port, id: id);
  }
}
