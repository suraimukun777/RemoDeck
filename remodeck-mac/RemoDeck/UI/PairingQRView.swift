import SwiftUI
import Darwin
import RemoDeckCore

enum LocalAddress {
    /// Best IPv4 for the pairing QR (PairingAddress: private address on Wi-Fi/Ethernet; never VPN,
    /// bridge or link-local).
    static func ipv4() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        var found: [(name: String, ip: String)] = []
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = p.pointee
            guard let sa = i.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(i.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 {
                found.append((String(cString: i.ifa_name), String(cString: buf)))
            }
        }
        return PairingAddress.best(found)
    }
}

struct PairingQRView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            if let port = model.listeningPort, let macId = model.macId, let ip = LocalAddress.ipv4() {
                QRImage(text: "remodeck://\(ip):\(port)?id=\(macId)")
                Text(String(localized: "Scan with RemoDeck on your iPhone")).lineLimit(1)
                Text("\(ip):\(String(port))").font(.caption.monospacedDigit()).foregroundColor(.secondary).lineLimit(1).truncationMode(.tail)
            } else if model.listeningPort == nil {
                Text(String(localized: "The server is not ready")).lineLimit(1)
            } else {
                Text(String(localized: "No network address found")).lineLimit(1)
            }
        }
        .padding(24)
        .frame(width: 360)
    }
}
