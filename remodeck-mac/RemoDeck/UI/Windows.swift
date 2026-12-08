import SwiftUI
import AppKit

/// Owns the auxiliary windows. One instance of each; re-showing brings it to the front.
@MainActor
final class WindowCoordinator {
    static let shared = WindowCoordinator()
    private var windows: [String: NSWindow] = [:]

    func showOnboarding(model: AppModel) {
        show("onboarding", title: String(localized: "Set Up RemoDeck"),
             onClose: { model.commitFirstLaunchLoginItemChoice() }) { OnboardingView(model: model) }
    }
    func showTrustedDevices(model: AppModel) {
        show("trusted", title: String(localized: "Trusted Devices")) { TrustedDevicesView(model: model) }
    }
    func showPairingQR(model: AppModel) {
        show("pairing", title: String(localized: "Connect New Device")) { PairingQRView(model: model) }
    }
    func closeOnboarding() { windows["onboarding"]?.close() }

    /// First launch only (or until the login-item choice has been made, e.g. after quitting mid-setup).
    func showOnboardingIfFirstLaunch(model: AppModel) {
        let key = "didShowOnboarding"
        guard !UserDefaults.standard.bool(forKey: key) || model.loginItemChoicePending else { return }
        UserDefaults.standard.set(true, forKey: key)
        showOnboarding(model: model)
    }

    private func show<V: View>(_ id: String, title: String, onClose: (() -> Void)? = nil,
                               @ViewBuilder content: () -> V) {
        NSApp.activate(ignoringOtherApps: true)
        if let w = windows[id] {
            w.makeKeyAndOrderFront(nil)
            return
        }
        let host = NSHostingController(rootView: content())
        let w = NSWindow(contentViewController: host)
        w.title = title
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        windows[id] = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.windows[id] = nil
                onClose?()
            }
        }
        w.makeKeyAndOrderFront(nil)
    }
}

enum QR {
    /// Crisp (non-interpolated) QR code image for `text`.
    static func image(_ text: String, size: CGFloat = 200) -> NSImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(text.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        let scale = max(1, floor(size / out.extent.width))
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rep = NSCIImageRep(ciImage: scaled)
        rep.size = NSSize(width: scaled.extent.width, height: scaled.extent.height)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}

struct QRImage: View {
    let text: String
    var body: some View {
        if let img = QR.image(text) {
            Image(nsImage: img).interpolation(.none).resizable().frame(width: img.size.width, height: img.size.height)
        }
    }
}
