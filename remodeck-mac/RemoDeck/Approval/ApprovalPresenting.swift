import Foundation

/// Shows the pairing approval dialog (PROTOCOL.md §4.7). See AlertApprovalPresenter.
/// Called on the main thread. `decide` may be called from any thread, at most once.
protocol ApprovalPresenting {
    func present(id: UUID, deviceName: String, sas: String, decide: @escaping (Bool) -> Void)
    /// Closes the alert only if it belongs to request `id` (a rejected concurrent request must not close another).
    func dismiss(id: UUID)
}

#if DEBUG
/// DEBUG builds only, and only when `REMODECK_AUTO_APPROVE=1` is set: approves every pairing request.
struct DebugAutoApprove: ApprovalPresenting {
    static var isEnabled: Bool { ProcessInfo.processInfo.environment["REMODECK_AUTO_APPROVE"] == "1" }

    func present(id: UUID, deviceName: String, sas: String, decide: @escaping (Bool) -> Void) {
        NSLog("RemoDeck DebugAutoApprove: approving %@ (SAS %@)", deviceName, sas)
        DispatchQueue.main.async { decide(true) }
    }
    func dismiss(id: UUID) {}
}
#endif

func makeApprovalPresenter() -> ApprovalPresenting {
    #if DEBUG
    if DebugAutoApprove.isEnabled { return DebugAutoApprove() }
    #endif
    return AlertApprovalPresenter()
}
