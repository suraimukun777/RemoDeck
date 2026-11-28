import Foundation
import Network
import RemoDeckCore

/// One accepted WebSocket connection: turns NWConnection messages into `Inbound` events and
/// performs the transport half of `Outbound` (send / close). Everything runs on the server's serial queue.
final class ConnectionAdapter {
    let session: Session
    let ip: String
    private let connection: NWConnection
    private let queue: DispatchQueue
    private let onEvent: (ConnectionAdapter, Inbound) -> Void
    private var closing = false
    private var reportedClosed = false
    /// A peer that stops reading must not make us queue without bound: over the cap the connection is dropped.
    private var backlog = SendBacklog()

    var id: UUID { session.id }

    init(connection: NWConnection, session: Session, queue: DispatchQueue,
         onEvent: @escaping (ConnectionAdapter, Inbound) -> Void) {
        self.connection = connection
        self.session = session
        self.queue = queue
        self.onEvent = onEvent
        ip = Self.sourceIP(connection.endpoint)
    }

    /// Source address for the per-IP handshake limit: no zone, IPv4-mapped IPv6 folded to IPv4.
    static func sourceIP(_ endpoint: NWEndpoint) -> String {
        guard case let .hostPort(host, _) = endpoint else { return "\(endpoint)" }
        var s: String
        switch host {
        case .ipv4(let a): s = "\(a)"
        case .ipv6(let a): s = "\(a)"
        case .name(let n, _): s = n
        @unknown default: s = "\(host)"
        }
        if let i = s.firstIndex(of: "%") { s = String(s[..<i]) }
        if s.lowercased().hasPrefix("::ffff:"), s.contains(".") { s = String(s.dropFirst(7)) }
        return s
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed, .cancelled: self.reportClosed()
            default: break
            }
        }
        connection.start(queue: queue)
        receiveNext()
    }

    private func receiveNext() {
        connection.receiveMessage { [weak self] content, context, _, error in
            // Once closing (Session closed / revoked), no further frame may reach the Session.
            guard let self, !self.reportedClosed, !self.closing else { return }
            if error != nil { self.cancel(); return }
            guard let meta = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                    as? NWProtocolWebSocket.Metadata else {
                self.cancel(); return   // EOF
            }
            let data = content ?? Data()
            switch meta.opcode {
            case .text:
                // th must hash exactly these bytes, so they go to Session untouched; invalid UTF-8 closes.
                guard String(data: data, encoding: .utf8) != nil else { self.cancel(); return }
                self.onEvent(self, .textBytes(data))
            case .binary:
                self.onEvent(self, .binary(data))
            case .close:
                self.cancel(); return
            default:
                break   // ping/pong are answered by Network.framework (autoReplyPing)
            }
            if !self.reportedClosed && !self.closing { self.receiveNext() }
        }
    }

    func send(text: String) { send(Data(text.utf8), opcode: .text) }
    func send(binary: Data) { send(binary, opcode: .binary) }

    private func send(_ data: Data, opcode: NWProtocolWebSocket.Opcode) {
        guard !closing, !reportedClosed else { return }
        let ctx = NWConnection.ContentContext(identifier: "msg",
                                              metadata: [NWProtocolWebSocket.Metadata(opcode: opcode)])
        let size = data.count
        guard backlog.reserve(size) else {
            NSLog("RemoDeck: send backlog exceeded, dropping connection %@", id.uuidString)
            cancel()
            return
        }
        connection.send(content: data, contentContext: ctx, isComplete: true,
                        completion: .contentProcessed { [weak self] _ in self?.backlog.completed(size) })
    }

    /// Graceful close: queued frames go out, then a WebSocket close frame, then the socket is cancelled.
    func close() {
        guard !closing, !reportedClosed else { return }
        closing = true
        let meta = NWProtocolWebSocket.Metadata(opcode: .close)
        meta.closeCode = .protocolCode(.normalClosure)
        let ctx = NWConnection.ContentContext(identifier: "close", metadata: [meta])
        connection.send(content: nil, contentContext: ctx, isComplete: true,
                        completion: .contentProcessed { [weak self] _ in self?.cancel() })
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.cancel() }   // peer not reading
    }

    /// Hard close, nothing more is sent (eviction, expiry, protocol violations at the transport level).
    func cancel() {
        closing = true
        connection.cancel()
        reportClosed()
    }

    private func reportClosed() {
        guard !reportedClosed else { return }
        reportedClosed = true
        connection.stateUpdateHandler = nil
        onEvent(self, .closed)
    }
}
