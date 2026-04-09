import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:remodeck/models/message.dart';

enum ConnectionStatus { disconnected, connecting, authenticating, connected }

class WebSocketService {
  WebSocketChannel? _channel;
  ConnectionStatus _status = ConnectionStatus.disconnected;
  final _statusController = StreamController<ConnectionStatus>.broadcast();
  final _messageController = StreamController<ServerMessage>.broadcast();
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  String? _lastUrl;
  int _reconnectAttempts = 0;
  bool _authFailed = false;
  static const _maxReconnectDelay = 30;

  ConnectionStatus get status => _status;
  Stream<ConnectionStatus> get statusStream => _statusController.stream;
  Stream<ServerMessage> get messageStream => _messageController.stream;

  void _setStatus(ConnectionStatus status) {
    _status = status;
    _statusController.add(status);
  }

  Future<void> connect(String url) async {
    _lastUrl = url;
    _reconnectAttempts = 0;
    await _doConnect(url);
  }

  Future<void> _doConnect(String url) async {
    _setStatus(ConnectionStatus.connecting);
    try {
      final uri = Uri.parse(url);
      _channel = WebSocketChannel.connect(uri);
      await _channel!.ready.timeout(const Duration(seconds: 5));
      _setStatus(ConnectionStatus.authenticating);

      _channel!.stream.listen(
        (data) {
          try {
            final msg = ServerMessage.fromJson(data as String);
            _messageController.add(msg);
            if (msg.type == 'connected') {
              _setStatus(ConnectionStatus.connected);
              _reconnectAttempts = 0;
              _startHeartbeat();
            } else if (msg.type == 'error') {
              // Auth failure — don't auto-reconnect, let the app handle it
              _authFailed = true;
            }
          } catch (e) {
            // ignore malformed messages
          }
        },
        onDone: () {
          final wasConnected = _status == ConnectionStatus.connected;
          _setStatus(ConnectionStatus.disconnected);
          _stopHeartbeat();
          // Only auto-reconnect if we were previously connected (connection drop)
          // Don't reconnect after auth failure
          if (wasConnected && !_authFailed) {
            _scheduleReconnect();
          }
          _authFailed = false;
        },
        onError: (_) {
          _setStatus(ConnectionStatus.disconnected);
          _stopHeartbeat();
          if (!_authFailed) {
            _scheduleReconnect();
          }
          _authFailed = false;
        },
      );
    } catch (e) {
      _setStatus(ConnectionStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void send(RemoDeckMessage message) {
    if (_status != ConnectionStatus.disconnected) {
      try {
        _channel?.sink.add(message.toJson());
      } catch (_) {}
    }
  }

  void sendRaw(String json) {
    if (_status != ConnectionStatus.disconnected) {
      try {
        _channel?.sink.add(json);
      } catch (_) {}
    }
  }

  void authenticate(String pin) {
    send(RemoDeckMessage.auth(pin));
  }

  void _startHeartbeat() {
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      send(RemoDeckMessage.ping());
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _scheduleReconnect() {
    if (_lastUrl == null) return;
    _reconnectAttempts++;
    final delay = (_reconnectAttempts * _reconnectAttempts)
        .clamp(1, _maxReconnectDelay);
    _reconnectTimer = Timer(Duration(seconds: delay), () {
      if (_status == ConnectionStatus.disconnected && _lastUrl != null) {
        _doConnect(_lastUrl!);
      }
    });
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _stopHeartbeat();
    _lastUrl = null;
    _channel?.sink.close();
    _setStatus(ConnectionStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _messageController.close();
  }
}
