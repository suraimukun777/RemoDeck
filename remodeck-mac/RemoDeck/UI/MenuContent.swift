import SwiftUI
import AppKit

struct MenuBarIcon: View {
    @ObservedObject var model: AppModel
    var body: some View { Image(systemName: model.iconSymbol) }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Text(statusText)
        if !model.accessibilityGranted {
            Button(String(localized: "⚠︎ Accessibility permission required")) {
                WindowCoordinator.shared.showOnboarding(model: model)
            }
        }
        if let alert = model.alert {
            Text("⚠︎ " + truncatedName(alert, max: 40))
            Button(String(localized: "Dismiss")) { model.alert = nil }
        }
        Divider()
        Button(String(localized: "Trusted Devices…")) { WindowCoordinator.shared.showTrustedDevices(model: model) }
        Button(String(localized: "Connect New Device…")) { WindowCoordinator.shared.showPairingQR(model: model) }
        Toggle(String(localized: "Launch at Login"), isOn: Binding(
            get: { model.loginItemEnabled },
            set: { model.setLoginItem($0) }))
        Toggle(String(localized: "Send Mac clipboard to iPhone"), isOn: $model.sendClipboard)
        if let err = model.loginItemError { Text("⚠︎ " + truncatedName(err, max: 40)) }
        if model.updateAvailable != nil {
            Button(String(localized: "Update available")) {
                if let url = model.updateURL, url.scheme == "https" { NSWorkspace.shared.open(url) }
            }
        }
        Divider()
        Button(String(localized: "Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

    private var statusText: String {
        switch model.serverStatus {
        case .starting: return String(localized: "Starting…")
        case .failed(let msg): return String(format: String(localized: "Error: %@"), truncatedName(msg, max: 40))
        case .ready:
            if let d = model.connectedDevice {
                return String(format: String(localized: "● Connected: %@"), truncatedName(d))
            }
            return String(localized: "Waiting for connection")
        }
    }
}
