import Foundation

/// Shows the pairing approval dialog (PROTOCOL.md §4.7). The real dialog arrives in Task 9.
/// Called on the main thread. `decide` may be called from any thread, at most once.
protocol ApprovalPresenting {
    func present(deviceName: String, sas: String, decide: @escaping (Bool) -> Void)
    func dismiss()
}

/// Until Task 9: logs the request and never decides, so pairing times out after 60s.
struct PendingApproval: ApprovalPresenting {
    func present(deviceName: String, sas: String, decide: @escaping (Bool) -> Void) {
        NSLog("RemoDeck: pairing request from %@ (SAS %@); no approval UI yet", deviceName, sas)
    }
    func dismiss() { NSLog("RemoDeck: approval dialog dismissed") }
}

#if DEBUG
/// DEBUG builds only, and only when `REMODECK_AUTO_APPROVE=1` is set: approves every pairing request.
struct DebugAutoApprove: ApprovalPresenting {
    static var isEnabled: Bool { ProcessInfo.processInfo.environment["REMODECK_AUTO_APPROVE"] == "1" }

    func present(deviceName: String, sas: String, decide: @escaping (Bool) -> Void) {
        NSLog("RemoDeck DebugAutoApprove: approving %@ (SAS %@)", deviceName, sas)
        DispatchQueue.main.async { decide(true) }
    }
    func dismiss() {}
}
#endif

func makeApprovalPresenter() -> ApprovalPresenting {
    #if DEBUG
    if DebugAutoApprove.isEnabled { return DebugAutoApprove() }
    #endif
    return PendingApproval()
}
