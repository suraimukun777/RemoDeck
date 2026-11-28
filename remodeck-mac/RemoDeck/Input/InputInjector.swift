import Foundation
import RemoDeckCore

/// Executes translated input on the Mac (`CGEventInjector` in the app).
protocol InputInjector {
    func perform(_ commands: [InputCommand])
    /// Releases every mouse button still held by an earlier `.down`. Called on the server queue
    /// when the ACTIVE session ends (close, revoke, takeover) and when Accessibility is lost, so a
    /// dropped connection can never leave the real button stuck (turning later moves into drags).
    func releaseAll()
}

#if DEBUG
/// Diagnostics-only injector (DEBUG builds). Logs only the command kind (and text length) in DEBUG builds:
/// typed text may be a password, so payloads are never logged.
struct LoggingInjector: InputInjector {
    func perform(_ commands: [InputCommand]) {
        #if DEBUG
        for c in commands { NSLog("RemoDeck LoggingInjector: %@", Self.summary(c)) }
        #endif
    }

    func releaseAll() {
        #if DEBUG
        NSLog("RemoDeck LoggingInjector: releaseAll")
        #endif
    }

    static func summary(_ c: InputCommand) -> String {
        switch c {
        case .text(let chunks): return "text(\(chunks.reduce(0) { $0 + $1.count }) chars)"
        default:
            // Case name only: key codes typed one by one could spell a password too.
            let d = String(describing: c)
            return String(d.prefix(while: { $0 != "(" }))
        }
    }
}
#endif
