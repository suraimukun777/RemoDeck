import Foundation
import ApplicationServices
import RemoDeckCore

enum ServerStatus: Equatable {
    case starting
    case ready(port: UInt16)
    case failed(String)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var serverStatus: ServerStatus = .starting
    @Published var connectedDevice: String?
    @Published var accessibilityGranted: Bool
    @Published var updateAvailable: String?   // newer version number; the menu item is hidden while nil
    var updateURL: URL?                        // https download page from version.json
    @Published var macId: String?
    @Published var loginItemEnabled = false
    /// True until the user has made the first-launch "open at login" choice.
    @Published var loginItemChoicePending = false
    /// The onboarding checkbox value (default on); applied when onboarding closes.
    @Published var firstLaunchLoginItemChoice = true
    /// Mac to iPhone clipboard sync (default on). Read from UserDefaults on the server queue; iPhone to Mac is unaffected.
    @Published var sendClipboard: Bool = AppModel.sendClipboardEnabled {
        didSet { UserDefaults.standard.set(sendClipboard, forKey: Self.sendClipboardKey) }
    }
    nonisolated static let sendClipboardKey = "sendMacClipboardToPhone"
    nonisolated static var sendClipboardEnabled: Bool {
        UserDefaults.standard.object(forKey: sendClipboardKey) as? Bool ?? true
    }
    @Published var loginItemError: String?
    /// Set by the app delegate: removes a device from the trust list and closes its sessions.
    var revokeDevice: ((String) throws -> Void)?
    /// One-off problem to show in the menu (e.g. an approved pairing that could not be saved).
    @Published var alert: String?
    let trust: TrustStore
    /// False when the trusted-device list could not be loaded; the server must not start then
    /// (an empty list would silently "forget" every paired iPhone).
    let trustLoaded: Bool

    init(trust: TrustStore? = nil) {
        accessibilityGranted = AXIsProcessTrusted()
        if let trust {
            self.trust = trust; trustLoaded = true
            return
        }
        do {
            self.trust = try KeychainTrustStore()
            trustLoaded = true
        } catch {
            NSLog("RemoDeck: failed to load trusted devices: %@", String(describing: error))
            self.trust = UnavailableTrustStore()
            trustLoaded = false
            serverStatus = .failed(String(format: String(localized: "Could not load trusted devices (%@)"), "\(error)"))
        }
    }
}

/// Stand-in when the Keychain list cannot be read: knows nobody and refuses every change.
private final class UnavailableTrustStore: TrustStore {
    struct Unavailable: Error {}
    func device(publicKey: Data) -> TrustedDevice? { nil }
    func add(_ d: TrustedDevice) throws { throw Unavailable() }
    func remove(id: String) throws { throw Unavailable() }
    func all() -> [TrustedDevice] { [] }
    func touch(id: String, at: Date) throws { throw Unavailable() }
}

// MARK: - UI state (Task 9)

import ServiceManagement

extension AppModel {
    /// Port the server is actually listening on, once ready.
    var listeningPort: UInt16? {
        if case .ready(let p) = serverStatus { return p }
        return nil
    }

    enum Icon { case normal, connected, warning }

    var icon: Icon {
        if !accessibilityGranted { return .warning }
        if case .failed = serverStatus { return .warning }
        return connectedDevice != nil ? .connected : .normal
    }

    var iconSymbol: String {
        switch icon {
        case .normal: return "display"
        case .connected: return "display.and.arrow.down"
        case .warning: return "exclamationmark.triangle"
        }
    }

    func refreshLoginItem() {
        loginItemEnabled = SMAppService.mainApp.status == .enabled
    }

    func setLoginItem(_ on: Bool) {
        // Any explicit change (menu toggle or onboarding) settles the first-launch choice.
        if loginItemChoicePending {
            loginItemChoicePending = false
            UserDefaults.standard.set(true, forKey: Self.didSetUpLoginItemKey)
        }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginItemError = nil
        } catch {
            loginItemError = String(format: String(localized: "Login item failed: %@"), error.localizedDescription)
        }
        refreshLoginItem()
    }

    static let didSetUpLoginItemKey = "didSetUpLoginItem"

    /// On the very first launch the login item is not registered yet: the onboarding window
    /// asks (checkbox, default on) and `commitFirstLaunchLoginItemChoice` applies it.
    /// Users who already went through setup (key set by any earlier version) are left untouched.
    func prepareLoginItemOnLaunch() {
        refreshLoginItem()
        loginItemChoicePending = !UserDefaults.standard.bool(forKey: Self.didSetUpLoginItemKey)
    }

    /// Called when the onboarding window closes; registers only if the user left the box checked.
    func commitFirstLaunchLoginItemChoice() {
        guard loginItemChoicePending else { return }
        if firstLaunchLoginItemChoice {
            setLoginItem(true)
        } else {
            loginItemChoicePending = false
            UserDefaults.standard.set(true, forKey: Self.didSetUpLoginItemKey)
        }
    }
}

func truncatedName(_ s: String, max: Int = 24) -> String {
    s.count > max ? String(s.prefix(max)) + "…" : s
}
