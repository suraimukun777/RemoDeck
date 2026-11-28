import Foundation
import ApplicationServices
import RemoDeckCore

enum ServerStatus: Equatable {
    case starting
    case ready(port: UInt16)
    case failed(String)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var serverStatus: ServerStatus = .starting
    @Published var connectedDevice: String?
    @Published var accessibilityGranted: Bool
    @Published var updateAvailable: String?
    /// One-off problem to show in the menu (e.g. an approved pairing that could not be saved).
    @Published var alert: String?
    let trust: TrustStore
    /// False when the trusted-device list could not be loaded; the server must not start then
    /// (an empty list would silently "forget" every paired iPhone).
    let trustLoaded: Bool

    init(trust: TrustStore? = nil) {
        accessibilityGranted = AXIsProcessTrusted()
        if let trust {
            self.trust = trust; trustLoaded = true
            return
        }
        do {
            self.trust = try KeychainTrustStore()
            trustLoaded = true
        } catch {
            NSLog("RemoDeck: failed to load trusted devices: %@", String(describing: error))
            self.trust = UnavailableTrustStore()
            trustLoaded = false
            serverStatus = .failed("信頼済みデバイスを読み込めませんでした (Keychain: \(error))")
        }
    }
}

/// Stand-in when the Keychain list cannot be read: knows nobody and refuses every change.
private final class UnavailableTrustStore: TrustStore {
    struct Unavailable: Error {}
    func device(publicKey: Data) -> TrustedDevice? { nil }
    func add(_ d: TrustedDevice) throws { throw Unavailable() }
    func remove(id: String) throws { throw Unavailable() }
    func all() -> [TrustedDevice] { [] }
    func touch(id: String, at: Date) throws { throw Unavailable() }
}
