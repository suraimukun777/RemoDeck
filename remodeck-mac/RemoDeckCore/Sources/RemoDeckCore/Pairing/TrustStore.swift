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
    func add(_ d: TrustedDevice)
    func remove(id: String)
    func all() -> [TrustedDevice]
    func touch(id: String, at: Date)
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
public final class KeychainTrustStore: TrustStore {
    private let item: KeychainItem
    private let mem = InMemoryTrustStore()
    private let lock = NSLock()

    public init(service: String = "com.remodeck.mac.trusted") {
        item = KeychainItem(service: service, account: "devices")
        if let data = try? item.read(), let list = try? JSONDecoder().decode([TrustedDevice].self, from: data) {
            list.forEach(mem.add)
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(mem.all()) else { return }
        try? item.write(data)
    }

    public func device(publicKey: Data) -> TrustedDevice? { mem.device(publicKey: publicKey) }
    public func all() -> [TrustedDevice] { mem.all() }
    public func add(_ d: TrustedDevice) { lock.lock(); defer { lock.unlock() }; mem.add(d); persist() }
    public func remove(id: String) { lock.lock(); defer { lock.unlock() }; mem.remove(id: id); persist() }
    public func touch(id: String, at: Date) { lock.lock(); defer { lock.unlock() }; mem.touch(id: id, at: at); persist() }

    /// Removes the Keychain item (used by tests).
    public func deleteAll() { lock.lock(); defer { lock.unlock() }; item.delete() }
}
