import Foundation

public struct TrustedDevice: Codable, Equatable, Identifiable {
    /// Same format as `Handshake.macId` applied to the device's static public key.
    public let id: String
    public var name: String
    public let publicKey: Data
    public let pairedAt: Date
    public var lastSeen: Date?

    public init(id: String, name: String, publicKey: Data, pairedAt: Date, lastSeen: Date? = nil) {
        self.id = id; self.name = name; self.publicKey = publicKey
        self.pairedAt = pairedAt; self.lastSeen = lastSeen
    }
}

public protocol TrustStore: AnyObject {
    func device(publicKey: Data) -> TrustedDevice?
    func add(_ d: TrustedDevice) throws
    func remove(id: String) throws
    func all() -> [TrustedDevice]
    func touch(id: String, at: Date) throws
}

public final class InMemoryTrustStore: TrustStore {
    private var devices: [TrustedDevice] = []
    private let lock = NSLock()
    public init() {}

    public func device(publicKey: Data) -> TrustedDevice? {
        lock.lock(); defer { lock.unlock() }
        return devices.first { $0.publicKey == publicKey }
    }
    public func add(_ d: TrustedDevice) {
        lock.lock(); defer { lock.unlock() }
        devices.removeAll { $0.id == d.id }
        devices.append(d)
    }
    public func remove(id: String) {
        lock.lock(); defer { lock.unlock() }
        devices.removeAll { $0.id == id }
    }
    public func all() -> [TrustedDevice] {
        lock.lock(); defer { lock.unlock() }
        return devices
    }
    public func touch(id: String, at: Date) {
        lock.lock(); defer { lock.unlock() }
        if let i = devices.firstIndex(where: { $0.id == id }) { devices[i].lastSeen = at }
    }
}

/// Persists the whole list as one JSON generic-password item.
/// Mutations roll back the in-memory state and rethrow if the Keychain write fails (no silent fail-open).
public final class KeychainTrustStore: TrustStore {
    private let item: KeychainItem
    private var devices: [TrustedDevice] = []
    private let lock = NSLock()

    /// Throws on any read/decode failure other than "item not found" (which starts empty).
    public init(service: String = "com.remodeck.mac.trusted") throws {
        item = KeychainItem(service: service, account: "devices")
        if let data = try item.read() {
            devices = try JSONDecoder().decode([TrustedDevice].self, from: data)
        }
    }

    private func mutate(_ change: (inout [TrustedDevice]) -> Void) throws {
        lock.lock(); defer { lock.unlock() }
        var next = devices
        change(&next)
        try item.write(try JSONEncoder().encode(next))
        devices = next
    }

    public func device(publicKey: Data) -> TrustedDevice? {
        lock.lock(); defer { lock.unlock() }
        return devices.first { $0.publicKey == publicKey }
    }
    public func all() -> [TrustedDevice] { lock.lock(); defer { lock.unlock() }; return devices }
    public func add(_ d: TrustedDevice) throws {
        try mutate { $0.removeAll { $0.id == d.id }; $0.append(d) }
    }
    public func remove(id: String) throws { try mutate { $0.removeAll { $0.id == id } } }
    public func touch(id: String, at: Date) throws {
        try mutate { if let i = $0.firstIndex(where: { $0.id == id }) { $0[i].lastSeen = at } }
    }

    /// Removes the Keychain item (used by tests).
    public func deleteAll() { lock.lock(); defer { lock.unlock() }; item.delete() }
}
