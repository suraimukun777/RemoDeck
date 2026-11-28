import AppKit
import ApplicationServices

/// The Accessibility (TCC) permission CGEvent posting needs.
enum AccessibilityPermission {
    static func isGranted() -> Bool { AXIsProcessTrusted() }

    /// Shows the system "RemoDeck would like to control this computer" prompt (only if not granted).
    static func prompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
