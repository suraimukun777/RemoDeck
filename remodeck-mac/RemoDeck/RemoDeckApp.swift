import SwiftUI
import AppKit
import CryptoKit
import RemoDeckCore

@main
struct RemoDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("RemoDeck", systemImage: "iphone.radiowaves.left.and.right") {
            MenuContent(model: delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var server: WebSocketServer?
    private let permission = PermissionMonitor(check: AccessibilityPermission.isGranted)
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        startPermissionMonitor()
        guard model.trustLoaded else { return }   // status already .failed
        let identity: Curve25519.KeyAgreement.PrivateKey
        do {
            identity = try KeychainIdentityStore().loadOrCreate()
        } catch {
            model.serverStatus = .failed("Mac の鍵を読み込めませんでした (Keychain: \(error))")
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
        server.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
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
                if !granted { self?.server?.permissionLost() }
            }
        }
        let monitor = permission
        permissionTimer = Timer.scheduledTimer(withTimeInterval: monitor.interval, repeats: true) { _ in
            monitor.poll()
        }
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Text(statusText)
        if let device = model.connectedDevice { Text("接続中: \(device)") }
        if model.accessibilityGranted {
            Text("アクセシビリティ: 許可済み")
        } else {
            Text("⚠︎ アクセシビリティ: 未許可（操作できません）")
            Button("アクセシビリティを許可…") { AccessibilityPermission.prompt() }
            Button("システム設定を開く") { AccessibilityPermission.openSettings() }
        }
        if let alert = model.alert {
            Text("⚠︎ \(alert)")
            Button("閉じる") { model.alert = nil }
        }
        Divider()
        Button("RemoDeck を終了") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

    private var statusText: String {
        switch model.serverStatus {
        case .starting: return "起動中…"
        case .ready(let port): return "待受中 (ポート \(port))"
        case .failed(let msg): return "エラー: \(msg)"
        }
    }
}
