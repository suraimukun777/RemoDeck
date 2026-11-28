import Foundation
import Security

enum KeychainError: Error, Equatable { case status(OSStatus) }

/// Minimal generic-password wrapper (one item per service/account).
struct KeychainItem {
    let service: String
    let account: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func read() throws -> Data? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let s = SecItemCopyMatching(q as CFDictionary, &out)
        if s == errSecItemNotFound { return nil }
        guard s == errSecSuccess else { throw KeychainError.status(s) }
        return out as? Data
    }

    func write(_ data: Data) throws {
        let s = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if s == errSecSuccess { return }
        guard s == errSecItemNotFound else { throw KeychainError.status(s) }
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let a = SecItemAdd(q as CFDictionary, nil)
        guard a == errSecSuccess else { throw KeychainError.status(a) }
    }

    func delete() { SecItemDelete(query as CFDictionary) }
}
