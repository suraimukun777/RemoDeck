import AppKit

/// Real pairing approval dialog (PROTOCOL.md §4.7). Non-blocking NSAlert: shown on main, the buttons
/// call `decide`; `dismiss()` (timeout/cancel) closes it without deciding. One alert at a time.
/// The SAS is never logged.
final class AlertApprovalPresenter: ApprovalPresenting {
    private var alert: NSAlert?
    private var decide: ((Bool) -> Void)?

    func present(deviceName: String, sas: String, decide: @escaping (Bool) -> Void) {
        guard alert == nil else { decide(false); return }   // already showing one
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = String(format: String(localized: "Connection from \"%@\""), truncatedName(deviceName, max: 20))
        a.addButton(withTitle: String(localized: "Allow"))
        let deny = a.addButton(withTitle: String(localized: "Deny"))
        deny.keyEquivalent = "\u{1b}"
        a.buttons[0].target = self; a.buttons[0].action = #selector(allow)
        deny.target = self; deny.action = #selector(deny(_:))

        let body = NSTextField(labelWithString: String(localized: "Allow only if it matches the number on your iPhone"))
        body.lineBreakMode = .byClipping
        let code = NSTextField(labelWithString: Self.format(sas))
        code.font = NSFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold)
        code.alignment = .center
        let stack = NSStackView(views: [body, code])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.alignment = .centerX
        stack.frame.size = stack.fittingSize
        a.accessoryView = stack

        self.alert = a
        self.decide = decide
        a.layout()
        a.window.level = .floating
        a.window.center()
        a.window.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        alert?.window.orderOut(nil)
        alert = nil
        decide = nil
    }

    @objc private func allow() { finish(true) }
    @objc private func deny(_ s: Any?) { finish(false) }

    private func finish(_ approved: Bool) {
        let d = decide
        dismiss()
        d?(approved)
    }

    /// "482913" -> "482 913".
    static func format(_ sas: String) -> String {
        guard sas.count == 6 else { return sas }
        return sas.prefix(3) + " " + sas.suffix(3)
    }
}
