import Foundation

/// Which local IPv4 goes into the pairing QR (`remodeck://<IP>:<port>`, PROTOCOL.md §2.1).
public enum PairingAddress {
    /// Interfaces the iPhone can never reach the Mac through: VPN tunnels, VM/Internet-sharing bridges,
    /// AirDrop/peer-to-peer links.
    static let excludedPrefixes = ["utun", "ipsec", "ppp", "bridge", "vmnet", "awdl", "llw", "ap", "gif", "stf", "anpi"]

    /// - Parameter candidates: (interface name, dotted IPv4) of every up, non-loopback interface.
    /// Rank: RFC 1918 on en0/en1 (built-in Wi-Fi/Ethernet) > RFC 1918 on other en* > other en* address.
    /// Link-local 169.254/16 and excluded interfaces are never chosen.
    public static func best(_ candidates: [(name: String, ip: String)]) -> String? {
        func rank(_ c: (name: String, ip: String)) -> Int? {
            guard c.name.hasPrefix("en"), !c.ip.hasPrefix("169.254."),
                  !excludedPrefixes.contains(where: { c.name.hasPrefix($0) }) else { return nil }
            let builtIn = c.name == "en0" || c.name == "en1"
            switch (isRFC1918(c.ip), builtIn) {
            case (true, true): return 0
            case (true, false): return 1
            default: return 2
            }
        }
        return candidates.enumerated()
            .compactMap { i, c in rank(c).map { (rank: $0, order: c.name == "en0" ? -1 : i, ip: c.ip) } }
            .min { ($0.rank, $0.order) < ($1.rank, $1.order) }?.ip
    }

    /// 10/8, 172.16/12, 192.168/16.
    public static func isRFC1918(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".").compactMap { UInt8($0) }
        guard parts.count == 4 else { return false }
        switch (parts[0], parts[1]) {
        case (10, _): return true
        case (172, 16...31): return true
        case (192, 168): return true
        default: return false
        }
    }
}
