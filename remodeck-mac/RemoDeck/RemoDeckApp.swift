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

    func applicationDidFinishLaunching(_ notification: Notification) {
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
        let server = WebSocketServer(
            model: model,
            makeSession: {
                // TODO(Task 8): permissionGranted = Accessibility check once the real injector exists.
                Session(macName: macName, identity: identity, trust: trust, arbiter: arbiter)
            },
            injector: LoggingInjector(),
            approval: makeApprovalPresenter(),
            macId: Handshake.macId(staticPublicKey: identity.publicKey),
            serviceName: macName)
        self.server = server
        server.start()
    }

    func applicationWillTerminate(_ notification: Notification) { server?.stop() }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Text(statusText)
        if let device = model.connectedDevice { Text("接続中: \(device)") }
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
