import SwiftUI

struct OnboardingView: View {
    @ObservedObject var model: AppModel
    @State private var step: Int

    static let appStoreURL = "https://apps.apple.com/app/id6761890907"

    init(model: AppModel) {
        self.model = model
        _step = State(initialValue: model.accessibilityGranted ? 2 : 1)
    }

    var body: some View {
        VStack(spacing: 14) {
            if step == 1 {
                Text(String(localized: "Step 1: Allow Accessibility")).font(.title3.bold()).lineLimit(1)
                Text(String(localized: "Needed to move the mouse and type")).lineLimit(1)
                Button(String(localized: "Open System Settings")) {
                    AccessibilityPermission.prompt()
                    AccessibilityPermission.openSettings()
                }
                .keyboardShortcut(.defaultAction)
                Text(String(localized: "Continues automatically once allowed")).font(.caption).foregroundColor(.secondary).lineLimit(1)
            } else {
                Text(String(localized: "Step 2: Open RemoDeck on your iPhone")).font(.title3.bold()).lineLimit(1)
                QRImage(text: Self.appStoreURL)
                Text(String(localized: "Scan to get the iPhone app")).lineLimit(1)
                Button(String(localized: "Done")) { WindowCoordinator.shared.closeOnboarding() }
                    .keyboardShortcut(.defaultAction)
            }
            if model.loginItemChoicePending {
                Divider()
                Toggle(String(localized: "Open RemoDeck when you log in"), isOn: $model.firstLaunchLoginItemChoice)
                    .toggleStyle(.checkbox)
            }
        }
        .padding(24)
        .frame(width: 400)
        .onChange(of: model.accessibilityGranted) { granted in
            if granted && step == 1 { step = 2 }
        }
    }
}
