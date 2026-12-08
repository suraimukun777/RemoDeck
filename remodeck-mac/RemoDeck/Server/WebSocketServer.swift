import Foundation
import AppKit
import Network
import RemoDeckCore

/// WebSocket listener + Bonjour advert (PROTOCOL.md §2, §2.1) and the glue that runs one `Session`
/// per connection. All listener, connection and Session work happens on one serial queue.
final class WebSocketServer {
    static let serviceType = "_remodeck._tcp"

    private let model: AppModel
    private let makeSession: () -> Session
    private let injector: InputInjector
    private let approval: ApprovalPresenting
    private let trust: TrustStore
    private let macId: String
    private let serviceName: String
    private let limiter = HandshakeLimiter()
    private let queue = DispatchQueue(label: "com.remodeck.mac.server")

    private var listener: NWListener?
    private var listenerGeneration = 0
    private var requestedPort: UInt16? = ListenerPolicy.defaultPort
    private var consecutiveFailures = 0
    private var running = false
    private var connections: [UUID: ConnectionAdapter] = [:]
    private var timer: DispatchSourceTimer?
    // Clipboard sync: only while a device is ACTIVE. These fields are server-queue only; NSPasteboard itself
    // is touched on the main thread only (read in pollClipboard, written in writeClipboard).
    private let clipboard = ClipboardSync()
    private var activeId: UUID?
    /// Pasteboard changeCount already consumed; nil until the baseline is read after a device connects.
    private var lastChangeCount: Int?
    private var pollInFlight = false
    private var wakeObserver: NSObjectProtocol?

    @MainActor
    init(model: AppModel, makeSession: @escaping () -> Session, injector: InputInjector,
         approval: ApprovalPresenting, macId: String, serviceName: String = Host.current().localizedName ?? "Mac") {
        self.model = model
        self.makeSession = makeSession
        self.injector = injector
        self.approval = approval
        self.trust = model.trust
        self.macId = macId
        self.serviceName = serviceName
    }

    // MARK: - Lifecycle

    func start() {
        queue.async { [self] in
            guard !running else { return }
            running = true
            requestedPort = ListenerPolicy.defaultPort
            startListener()
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 0.5, repeating: 0.5)
            t.setEventHandler { [weak self] in self?.onTimer() }
            t.resume()
            timer = t
        }
        // Sleep/wake and network changes can leave the listener dead or the Bonjour advert stale.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.queue.async {
                guard self.running else { return }
                // A healthy listener keeps its port (and Bonjour advert); restarting it would race the
                // asynchronous cancel into EADDRINUSE on 8765 and a random port.
                guard ListenerPolicy.shouldRestartOnWake(self.listener.map { Self.like($0.state) }) else {
                    NSLog("RemoDeck: woke from sleep, listener still ready")
                    return
                }
                NSLog("RemoDeck: woke from sleep, restarting listener")
                self.requestedPort = ListenerPolicy.defaultPort
                self.consecutiveFailures = 0
                self.startListener()
            }
        }
    }

    func stop() {
        if let o = wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(o); wakeObserver = nil }
        queue.sync {
            injector.releaseAll()
            running = false
            timer?.cancel(); timer = nil
            stopListener()
            for c in connections.values { c.cancel() }
        }
    }

    /// Accessibility changed. Lost: drop any held-button state (the next session must not start mid-drag).
    /// Either way the ACTIVE phone is told once (§6.1: mac_permission_missing / mac_permission_ok).
    func permissionChanged(granted: Bool) {
        queue.async { [self] in
            if !granted { injector.releaseAll() }
            for c in Array(connections.values) { execute(c.session.permissionChanged(granted), for: c) }
        }
    }

    /// Removes the device from the trusted list and closes every session belonging to it.
    /// Called from the main thread with `queue.sync`: code running on the server queue must NEVER
    /// `DispatchQueue.main.sync` (deadlock); hop to main with `async` only.
    func revoke(deviceId: String) throws {
        try queue.sync {
            try trust.remove(id: deviceId)
            for c in connections.values where c.session.deviceId == deviceId {
                NSLog("RemoDeck: revoked %@, closing session %@", deviceId, c.id.uuidString)
                // Session first: it releases the slot and stops accepting input before the socket closes.
                execute(c.session.revoked(), for: c)
                c.close()
            }
        }
    }

    // MARK: - Listener

    private func stopListener() {
        listenerGeneration += 1
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
    }

    private func startListener() {
        stopListener()
        let generation = listenerGeneration
        let port = requestedPort
        setStatus(.starting)

        // §2 liveness: a phone that vanished (Wi-Fi loss, sleep) is detected in ~11s instead of holding
        // its session until the OS gives up. Accepted connections inherit these TCP options.
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = ListenerPolicy.keepaliveIdle
        tcp.keepaliveInterval = ListenerPolicy.keepaliveInterval
        tcp.keepaliveCount = ListenerPolicy.keepaliveCount
        tcp.noDelay = true   // small, latency-sensitive input frames
        let params = NWParameters(tls: nil, tcp: tcp)
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = FrameCipher.maxFrameBytes   // §2: larger frames close the connection
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)

        let l: NWListener
        do {
            if let port, let p = NWEndpoint.Port(rawValue: port) {
                l = try NWListener(using: params, on: p)
            } else {
                l = try NWListener(using: params)
            }
        } catch {
            NSLog("RemoDeck: cannot create listener on %@: %@", port.map(String.init) ?? "any", "\(error)")
            handle(state: .failed(Self.failure(error)), generation: generation)
            return
        }
        l.service = NWListener.Service(name: serviceName, type: Self.serviceType, domain: nil,
                                       txtRecord: NWTXTRecord(["v": "1", "id": macId]))
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard let self, generation == self.listenerGeneration, self.running else { return }
            if case .ready = state, let p = l?.port?.rawValue { self.consecutiveFailures = 0; self.setStatus(.ready(port: p)) }
            self.handle(state: Self.like(state), generation: generation)
        }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        listener = l
        l.start(queue: queue)
    }

    private func handle(state: NWListenerStateLike, generation: Int) {
        guard generation == listenerGeneration, running else { return }
        switch ListenerPolicy.nextAction(after: state, port: requestedPort, consecutiveFailures: consecutiveFailures) {
        case .none:
            break
        case .fallbackToAnyPort:
            NSLog("RemoDeck: port %d in use, falling back to a system-chosen port", Int(requestedPort ?? 0))
            requestedPort = nil
            startListener()
        case .restart(let delay):
            consecutiveFailures += 1
            NSLog("RemoDeck: listener stopped (%@), restarting in %.0fs", "\(state)", delay)
            stopListener()
            setStatus(.failed(String(localized: "Restarting listener…")))
            let g = listenerGeneration
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.running, g == self.listenerGeneration else { return }
                self.startListener()
            }
        }
    }

    private static func like(_ s: NWListener.State) -> NWListenerStateLike {
        switch s {
        case .setup: return .setup
        case .waiting(let e): return .waiting(failure(e))
        case .ready: return .ready
        case .failed(let e): return .failed(failure(e))
        case .cancelled: return .cancelled
        @unknown default: return .setup
        }
    }

    private static func failure(_ e: Error) -> NWListenerStateLike.Failure {
        if case let NWError.posix(code) = e, code == .EADDRINUSE { return .addressInUse }
        return .other("\(e)")
    }

    // MARK: - Connections

    private func accept(_ conn: NWConnection) {
        let adapter = ConnectionAdapter(connection: conn, session: makeSession(), queue: queue) { [weak self] a, event in
            self?.deliver(event, to: a)
        }
        connections[adapter.id] = adapter
        // §2: at most 8 unconfirmed handshakes, 2 per IP; the oldest ones are closed without a word.
        for evicted in limiter.accept(id: adapter.id, ip: adapter.ip, now: MonotonicClock.now()) {
            connections[evicted]?.cancel()
        }
        adapter.start()
    }

    private func deliver(_ event: Inbound, to adapter: ConnectionAdapter) {
        guard connections[adapter.id] === adapter else { return }
        let out = adapter.session.receive(event)
        if case .closed = event {
            connections[adapter.id] = nil
            limiter.closed(id: adapter.id)
        }
        execute(out, for: adapter)
    }

    private func onTimer() {
        for id in limiter.expired(now: MonotonicClock.now()) {   // §4.9: 5s from accept to confirm
            if let c = connections[id] { c.cancel() } else { limiter.closed(id: id) }
        }
        for c in Array(connections.values) { execute(c.session.tick(), for: c) }
        pollClipboard()
    }

    /// Mac to iPhone. Plain text only; over-size text is skipped (never truncated); contents are never logged.
    /// Reads the pasteboard on main, then hops back to the server queue for the session work.
    private func pollClipboard() {
        guard let id = activeId, connections[id] != nil, let since = lastChangeCount, !pollInFlight else { return }
        pollInFlight = true
        DispatchQueue.main.async { [weak self] in
            let pb = NSPasteboard.general
            let count = pb.changeCount
            var snapshot: (types: [String], text: String?)?
            if count != since, AppModel.sendClipboardEnabled {
                let types = (pb.types ?? []).map(\.rawValue)
                // Concealed/transient items are never read.
                snapshot = (types, ClipboardSync.shouldSync(types: types) ? pb.string(forType: .string) : nil)
            }
            self?.queue.async { self?.clipboardPolled(id: id, since: since, count: count, snapshot: snapshot) }
        }
    }

    /// Server queue. `snapshot` is nil when sync is off (the change is still consumed).
    private func clipboardPolled(id: UUID, since: Int, count: Int, snapshot: (types: [String], text: String?)?) {
        pollInFlight = false
        // A different device connected (or the baseline was reset) while main was reading: discard.
        guard activeId == id, lastChangeCount == since, let adapter = connections[id], count != since else { return }
        lastChangeCount = count   // consumed even when sync is off: turning it on never sends old copies
        guard let snapshot else { clipboard.changeSkipped(); return }
        guard ClipboardSync.shouldSync(types: snapshot.types), let text = snapshot.text else {
            clipboard.changeSkipped()   // consumed, never sent
            return
        }
        guard let toSend = clipboard.localChanged(text: text) else {
            #if DEBUG
            if !ClipboardSync.fits(text) { NSLog("RemoDeck: clipboard too large to sync (%d chars)", text.count) }
            #endif
            return
        }
        execute(adapter.session.sendClipboard(toSend), for: adapter)
    }

    /// iPhone to Mac, from the ACTIVE session only. The echo marker is set here (server queue) before the
    /// main-thread write, so the poll that sees the change recognises it as our own.
    private func writeClipboard(_ text: String, from adapter: ConnectionAdapter) {
        guard adapter.id == activeId else { return }
        let value = clipboard.remoteReceived(text: text)
        DispatchQueue.main.async {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(value, forType: .string)
        }
    }

    /// Server queue: after a device connects, read the current changeCount on main as the baseline, so
    /// what was copied before connecting is not sent.
    private func resetClipboardBaseline(for id: UUID) {
        lastChangeCount = nil
        DispatchQueue.main.async { [weak self] in
            let count = NSPasteboard.general.changeCount
            self?.queue.async {
                guard let self, self.activeId == id, self.lastChangeCount == nil else { return }
                self.lastChangeCount = count
            }
        }
    }

    private func execute(_ out: [Outbound], for adapter: ConnectionAdapter) {
        for o in out {
            switch o {
            case .sendText(let s): adapter.send(text: s)
            case .sendBinary(let d): adapter.send(binary: d)
            case .close: adapter.close()
            case .confirmed: limiter.confirmed(id: adapter.id)
            case let .requestApproval(name, sas):
                let session = adapter.session
                DispatchQueue.main.async { [weak self, approval] in
                    approval.present(id: session.id, deviceName: name, sas: sas) { approved in
                        self?.queue.async {
                            guard let self, let a = self.connections[session.id] else { return }
                            self.execute(session.approvalDecided(approved), for: a)
                        }
                    }
                }
            case .cancelApproval:
                let sid = adapter.session.id
                DispatchQueue.main.async { [approval] in approval.dismiss(id: sid) }
            case .input(let commands):
                injector.perform(commands)
            case .deviceConnected(let name):
                #if DEBUG
                NSLog("RemoDeck: device connected: %@", name)
                #else
                NSLog("RemoDeck: device connected")   // the phone's user-chosen name stays out of release logs
                #endif
                activeId = adapter.id
                clipboard.reset()
                resetClipboardBaseline(for: adapter.id)
                onMain { $0.connectedDevice = name }
            case .deviceDisconnected:
                // Every end of an ACTIVE session (close, revoke, protocol error) reports this.
                injector.releaseAll()
                if activeId == adapter.id { activeId = nil }
                NSLog("RemoDeck: device disconnected")
                onMain { $0.connectedDevice = nil }
            case .kickSession(let id):
                // Takeover (§4.8) or the same phone reconnecting over its stale session (§4.7).
                // The kicked session intentionally emits no .deviceDisconnected: the slot, activeId and the
                // menu already belong to the new session (its .deviceConnected follows in this same batch),
                // and a disconnect here would clear them. Held input is released explicitly instead.
                injector.releaseAll()
                if let other = connections[id] { execute(other.session.takenOver(), for: other) }
            case .clipboardFromPhone(let text):
                writeClipboard(text, from: adapter)   // never log the contents
            case .pairingStoreFailed:
                NSLog("RemoDeck: approved pairing could not be saved to the Keychain")
                onMain { $0.alert = String(localized: "Could not save pairing. Please try again.") }
            }
        }
    }

    // MARK: - Model updates

    private func setStatus(_ s: ServerStatus) { onMain { $0.serverStatus = s } }

    private func onMain(_ body: @escaping @MainActor (AppModel) -> Void) {
        let model = self.model
        DispatchQueue.main.async { MainActor.assumeIsolated { body(model) } }
    }
}
