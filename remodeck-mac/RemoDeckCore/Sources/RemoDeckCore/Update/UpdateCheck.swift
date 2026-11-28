import Foundation

/// `version.json`: `{"mac":{"version":"1.0.1","url":"https://..."}}`.
public enum UpdateCheck {
    public struct ParseError: Error {}

    /// Dotted numeric comparison ("1.0.10" > "1.0.9", missing parts are 0). Unparseable input is never newer.
    public static func isNewer(remote: String, current: String) -> Bool {
        guard let r = components(remote), let c = components(current) else { return false }
        for i in 0..<max(r.count, c.count) {
            let a = i < r.count ? r[i] : 0, b = i < c.count ? c[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    private static func components(_ v: String) -> [Int]? {
        let parts = v.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty else { return nil }
        var out: [Int] = []
        for p in parts {
            guard !p.isEmpty, p.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(p) else { return nil }
            out.append(n)
        }
        return out
    }

    /// Only `https` download URLs are accepted.
    public static func parse(_ data: Data) throws -> (version: String, url: URL) {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mac = root["mac"] as? [String: Any],
              let version = mac["version"] as? String, components(version) != nil,
              let s = mac["url"] as? String, let url = URL(string: s),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false
        else { throw ParseError() }
        return (version, url)
    }
}
