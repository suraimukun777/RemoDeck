import Foundation
import CryptoKit

public protocol IdentityStore {
    func loadOrCreate() throws -> Curve25519.KeyAgreement.PrivateKey
}

public struct KeychainIdentityStore: IdentityStore {
    private let item: KeychainItem

    public init(service: String = "com.remodeck.mac.identity") {
        item = KeychainItem(service: service, account: "static-key")
    }

    public func loadOrCreate() throws -> Curve25519.KeyAgreement.PrivateKey {
        if let raw = try item.read() {
            return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: raw)
        }
        let key = Curve25519.KeyAgreement.PrivateKey()
        try item.write(key.rawRepresentation)
        return key
    }

    /// Removes the Keychain item (used by tests).
    public func deleteForTesting() { item.delete() }
}
