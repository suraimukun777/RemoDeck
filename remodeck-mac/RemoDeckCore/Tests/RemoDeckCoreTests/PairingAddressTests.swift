import XCTest
@testable import RemoDeckCore

final class PairingAddressTests: XCTestCase {
    func test_prefersPrivateIPv4OnWiFiOrEthernet() {
        XCTAssertEqual(PairingAddress.best([("utun3", "10.8.0.2"), ("bridge100", "192.168.64.1"),
                                            ("en0", "192.168.1.20")]), "192.168.1.20")
        XCTAssertEqual(PairingAddress.best([("en1", "172.20.10.3"), ("en0", "169.254.3.4")]), "172.20.10.3")
        XCTAssertEqual(PairingAddress.best([("en5", "10.0.0.9"), ("en0", "10.0.0.8")]), "10.0.0.8", "en0/en1 first")
    }

    func test_avoidsVPNBridgeAndLinkLocal() {
        XCTAssertEqual(PairingAddress.best([("utun0", "10.8.0.2"), ("en0", "169.254.1.1")]), nil)
        XCTAssertEqual(PairingAddress.best([("bridge0", "192.168.2.1"), ("awdl0", "192.168.3.1")]), nil)
        XCTAssertEqual(PairingAddress.best([("ipsec0", "10.1.1.1"), ("llw0", "10.1.1.2")]), nil)
    }

    func test_fallsBackToOtherEthernetOrPublicAddress() {
        XCTAssertEqual(PairingAddress.best([("en7", "192.168.50.2")]), "192.168.50.2", "USB/Thunderbolt Ethernet")
        XCTAssertEqual(PairingAddress.best([("en0", "203.0.113.5")]), "203.0.113.5", "non-RFC 1918 LAN still works")
        XCTAssertEqual(PairingAddress.best([("en0", "203.0.113.5"), ("en1", "192.168.0.5")]), "192.168.0.5")
    }

    func test_isPrivate() {
        for ip in ["10.0.0.1", "172.16.0.1", "172.31.255.255", "192.168.0.1"] { XCTAssertTrue(PairingAddress.isRFC1918(ip), ip) }
        for ip in ["172.15.0.1", "172.32.0.1", "192.169.0.1", "11.0.0.1", "169.254.1.1", "x"] {
            XCTAssertFalse(PairingAddress.isRFC1918(ip), ip)
        }
    }
}
