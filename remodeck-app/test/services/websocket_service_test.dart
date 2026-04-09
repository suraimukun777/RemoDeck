import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/websocket_service.dart';

void main() {
  group('ConnectionState', () {
    test('initial state is disconnected', () {
      expect(ConnectionStatus.disconnected.name, 'disconnected');
    });

    test('all states exist', () {
      expect(ConnectionStatus.values.length, 4);
      expect(ConnectionStatus.values, contains(ConnectionStatus.disconnected));
      expect(ConnectionStatus.values, contains(ConnectionStatus.connecting));
      expect(ConnectionStatus.values, contains(ConnectionStatus.authenticating));
      expect(ConnectionStatus.values, contains(ConnectionStatus.connected));
    });
  });

  group('WebSocketService', () {
    test('initial status is disconnected', () {
      final service = WebSocketService();
      expect(service.status, ConnectionStatus.disconnected);
      service.dispose();
    });
  });
}
