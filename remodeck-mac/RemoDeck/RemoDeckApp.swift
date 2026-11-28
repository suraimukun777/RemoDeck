import SwiftUI
import AppKit
import CryptoKit
import RemoDeckCore

@main
struct RemoDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: delegate.model)
        } label: {
            MenuBarIcon(model: delegate.model)
        }
    }
}

struct ServerUnavailable: LocalizedError {
    var errorDescription: String? { String(localized: "The server is not running") }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var server: WebSocketServer?
    private let permission = PermissionMonitor(check: AccessibilityPermission.isGranted)
    private var permissionTimer: Timer?
    private var updateChecker: UpdateChecker?

    func applicationDidFinishLaunching(_ notification: Notification) {
        startPermissionMonitor()
        let checker = UpdateChecker(model: model)
        updateChecker = checker
        checker.start()
        model.enableLoginItemOnFirstLaunch()
        WindowCoordinator.shared.showOnboardingIfFirstLaunch(model: model)
        guard model.trustLoaded else { return }   // status already .failed
        let identity: Curve25519.KeyAgreement.PrivateKey
        do {
            identity = try KeychainIdentityStore().loadOrCreate()
        } catch {
            model.serverStatus = .failed(String(format: String(localized: "Could not load the Mac key (%@)"), "\(error)"))
            return
        }
        let macName = Host.current().localizedName ?? "Mac"
        let trust = model.trust
        let arbiter = Arbiter()
        let permission = self.permission
        let server = WebSocketServer(
            model: model,
            makeSession: {
                // Read on the server queue: the monitor's lock-protected flag, never AppModel.
                Session(macName: macName, identity: identity, trust: trust, arbiter: arbiter,
                        permissionGranted: { permission.isGranted })
            },
            injector: CGEventInjector(),
            approval: makeApprovalPresenter(),
            macId: Handshake.macId(staticPublicKey: identity.publicKey),
            serviceName: macName)
        self.server = server
        model.macId = Handshake.macId(staticPublicKey: identity.publicKey)
        model.revokeDevice = { [weak server] id in
            guard let server else { throw ServerUnavailable() }
            try server.revoke(deviceId: id)
        }
        server.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        updateChecker?.stop()
        server?.stop()
    }

    /// Accessibility can be granted or revoked in System Settings at any time; poll it.
    private func startPermissionMonitor() {
        let model = self.model
        model.accessibilityGranted = permission.isGranted
        permission.onChange = { [weak self] granted in
            NSLog("RemoDeck: accessibility permission %@", granted ? "granted" : "missing")
            MainActor.assumeIsolated {   // poll() runs on main
                model.accessibilityGranted = granted
                self?.server?.permissionChanged(granted: granted)
            }
        }
        let monitor = permission
        // .common modes: keep polling while a menu is open or a window is being dragged/resized.
        let timer = Timer(timeInterval: monitor.interval, repeats: true) { _ in monitor.poll() }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }
}

