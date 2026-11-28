import XCTest
import CryptoKit
@testable import RemoDeckCore

final class TrustStoreTests: XCTestCase {
    private func device(_ n: String) -> TrustedDevice {
        let pub = Curve25519.KeyAgreement.PrivateKey().publicKey
        return TrustedDevice(id: Handshake.macId(staticPublicKey: pub), name: n,
                             publicKey: pub.rawRepresentation, pairedAt: Date(timeIntervalSince1970: 1000), lastSeen: nil)
    }

    private func exercise(_ s: TrustStore) {
        let d = device("iPhone")
        XCTAssertNil(s.device(publicKey: d.publicKey))
        s.add(d)
        XCTAssertEqual(s.device(publicKey: d.publicKey), d)
        XCTAssertEqual(s.all(), [d])
        s.touch(id: d.id, at: Date(timeIntervalSince1970: 2000))
        XCTAssertEqual(s.device(publicKey: d.publicKey)?.lastSeen, Date(timeIntervalSince1970: 2000))
        s.remove(id: d.id)
        XCTAssertNil(s.device(publicKey: d.publicKey))
        XCTAssertTrue(s.all().isEmpty)
    }

    func test_inMemoryStoreAddFindRemove() { exercise(InMemoryTrustStore()) }

    func test_keychainStoreRoundTrips() {
        let service = "com.remodeck.mac.test.trusted.\(UUID().uuidString)"
        let s = KeychainTrustStore(service: service)
        defer { s.deleteAll() }
        exercise(s)
        let d = device("Persisted")
        s.add(d)
        XCTAssertEqual(KeychainTrustStore(service: service).all(), [d])
    }

    func test_identityIsStableAcrossLoads() throws {
        let service = "com.remodeck.mac.test.identity.\(UUID().uuidString)"
        let s = KeychainIdentityStore(service: service)
        defer { s.deleteForTesting() }
        let a = try s.loadOrCreate()
        let b = try KeychainIdentityStore(service: service).loadOrCreate()
        XCTAssertEqual(a.publicKey.rawRepresentation, b.publicKey.rawRepresentation)
    }
}
