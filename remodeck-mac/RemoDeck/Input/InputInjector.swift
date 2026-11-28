import Foundation
import RemoDeckCore

/// Executes translated input on the Mac (`CGEventInjector` in the app).
protocol InputInjector {
    func perform(_ commands: [InputCommand])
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
