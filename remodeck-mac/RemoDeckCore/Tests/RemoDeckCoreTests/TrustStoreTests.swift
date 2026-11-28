import XCTest
import CryptoKit
@testable import RemoDeckCore

final class TrustStoreTests: XCTestCase {
    private func device(_ n: String) -> TrustedDevice {
        let pub = Curve25519.KeyAgreement.PrivateKey().publicKey
        return TrustedDevice(id: Handshake.macId(staticPublicKey: pub), name: n,
                             publicKey: pub.rawRepresentation, pairedAt: Date(timeIntervalSince1970: 1000), lastSeen: nil)
    }

    private func exercise(_ s: TrustStore) throws {
        let d = device("iPhone")
        XCTAssertNil(s.device(publicKey: d.publicKey))
        try s.add(d)
        XCTAssertEqual(s.device(publicKey: d.publicKey), d)
        XCTAssertEqual(s.all(), [d])
        try s.touch(id: d.id, at: Date(timeIntervalSince1970: 2000))
        XCTAssertEqual(s.device(publicKey: d.publicKey)?.lastSeen, Date(timeIntervalSince1970: 2000))
        try s.remove(id: d.id)
        XCTAssertNil(s.device(publicKey: d.publicKey))
        XCTAssertTrue(s.all().isEmpty)
    }

    func test_inMemoryStoreAddFindRemove() throws { try exercise(InMemoryTrustStore()) }

    func test_keychainStoreRoundTrips() throws {
        let service = "com.remodeck.mac.test.trusted.\(UUID().uuidString)"
        let s = try KeychainTrustStore(service: service)
        defer { s.deleteAll() }
        try exercise(s)
        let d = device("Persisted")
        try s.add(d)
        XCTAssertEqual(try KeychainTrustStore(service: service).all(), [d])
    }

    func test_identityIsStableAcrossLoads() throws {
        let service = "com.remodeck.mac.test.identity.\(UUID().uuidString)"
        let s = KeychainIdentityStore(service: service)
        defer { s.deleteForTesting() }
        let a = try s.loadOrCreate()
        let b = try KeychainIdentityStore(service: service).loadOrCreate()
        XCTAssertEqual(a.publicKey.rawRepresentation, b.publicKey.rawRepresentation)
    }

    func test_corruptStoredListThrowsAndIsNotOverwritten() throws {
        let service = "com.remodeck.mac.test.trusted.\(UUID().uuidString)"
        let item = KeychainItem(service: service, account: "devices")
        defer { item.delete() }
        try item.write(Data("not json".utf8))
        XCTAssertThrowsError(try KeychainTrustStore(service: service))
        XCTAssertEqual(try item.read(), Data("not json".utf8))
    }
}
