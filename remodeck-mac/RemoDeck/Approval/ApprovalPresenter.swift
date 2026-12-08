import AppKit

/// Real pairing approval dialog (PROTOCOL.md §4.7). Non-blocking NSAlert: shown on main, the buttons
/// call `decide`; `dismiss()` (timeout/cancel) closes it without deciding. One alert at a time.
/// The SAS is never logged.
final class AlertApprovalPresenter: ApprovalPresenting {
    private var alert: NSAlert?
    private var decide: ((Bool) -> Void)?
    private var currentId: UUID?
    private var enableWork: DispatchWorkItem?

    func present(id: UUID, deviceName: String, sas: String, decide: @escaping (Bool) -> Void) {
        guard alert == nil else { decide(false); return }   // already showing one
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = String(format: String(localized: "Connection from \"%@\""), truncatedName(deviceName, max: 20))
        // Deny is the default (Return) and Esc; Allow has no key equivalent and is disabled for the first
        // second, so typing at the moment the alert appears can never approve a pairing.
        let allowBtn = a.addButton(withTitle: String(localized: "Allow"))
        let deny = a.addButton(withTitle: String(localized: "Deny"))
        allowBtn.keyEquivalent = ""
        deny.keyEquivalent = "\r"
        allowBtn.isEnabled = false
        // Keyboard focus can never land on Allow, so Space (Full Keyboard Access) cannot approve either:
        // Allow takes no first responder, and Deny is the window's initial and current first responder.
        allowBtn.refusesFirstResponder = true
        allowBtn.target = self; allowBtn.action = #selector(allow)
        deny.target = self; deny.action = #selector(deny(_:))
        let work = DispatchWorkItem { [weak allowBtn] in allowBtn?.isEnabled = true }
        enableWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)

        let body = NSTextField(labelWithString: String(localized: "Allow only if it matches the number on your iPhone"))
        body.lineBreakMode = .byClipping
        let code = NSTextField(labelWithString: Self.format(sas))
        code.font = NSFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold)
        code.alignment = .center
        let stack = NSStackView(views: [body, code])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.alignment = .centerX
        // Invisible 1pt button giving Deny the Esc key (NSAlert only binds Esc to a button titled "Cancel").
        let esc = NSButton(title: "", target: self, action: #selector(deny(_:)))
        esc.keyEquivalent = "\u{1b}"
        esc.isBordered = false
        esc.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        stack.addArrangedSubview(esc)
        stack.frame.size = stack.fittingSize
        a.accessoryView = stack

        self.alert = a
        self.currentId = id
        self.decide = decide
        a.layout()
        a.window.level = .floating
        a.window.center()
        a.window.initialFirstResponder = deny
        a.window.makeKeyAndOrderFront(nil)
        a.window.makeFirstResponder(deny)
    }

    func dismiss(id: UUID) {
        guard id == currentId else { return }
        close()
    }

    private func close() {
        enableWork?.cancel(); enableWork = nil
        alert?.window.orderOut(nil)
        alert = nil
        decide = nil
        currentId = nil
    }

    @objc private func allow() { finish(true) }
    @objc private func deny(_ s: Any?) { finish(false) }

    private func finish(_ approved: Bool) {
        let d = decide
        close()
        d?(approved)
    }

    /// "482913" -> "482 913".
    static func format(_ sas: String) -> String {
        guard sas.count == 6 else { return sas }
        return sas.prefix(3) + " " + sas.suffix(3)
    }
}
