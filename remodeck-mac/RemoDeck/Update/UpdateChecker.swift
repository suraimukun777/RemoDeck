import Foundation
import RemoDeckCore

/// Checks https://remodeck.vercel.app/version.json at launch and every 24 hours.
/// Failures are silent; the next scheduled check simply tries again.
@MainActor
final class UpdateChecker {
    static let endpoint = URL(string: "https://remodeck.vercel.app/version.json")!
    private let model: AppModel
    private var timer: Timer?

    init(model: AppModel) { self.model = model }

    func start() {
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func check() {
        var req = URLRequest(url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            guard let data, (response as? HTTPURLResponse)?.statusCode == 200,
                  let found = try? UpdateCheck.parse(data),
                  let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  UpdateCheck.isNewer(remote: found.version, current: current) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.model.updateAvailable = found.version
                    self?.model.updateURL = found.url
                }
            }
        }.resume()
    }
}
