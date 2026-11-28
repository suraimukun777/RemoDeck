import Foundation
import RemoDeckCore

/// Executes translated input on the Mac. The real CGEvent implementation arrives in Task 8.
protocol InputInjector {
    func perform(_ commands: [InputCommand])
}

/// Placeholder injector: only logs what would be injected.
struct LoggingInjector: InputInjector {
    func perform(_ commands: [InputCommand]) {
        for c in commands { NSLog("RemoDeck LoggingInjector: %@", String(describing: c)) }
    }
}
