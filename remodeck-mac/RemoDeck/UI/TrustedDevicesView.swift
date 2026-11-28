import SwiftUI
import RemoDeckCore

struct TrustedDevicesView: View {
    @ObservedObject var model: AppModel
    @State private var devices: [TrustedDevice] = []
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if devices.isEmpty {
                Text(String(localized: "No trusted devices")).foregroundColor(.secondary).lineLimit(1)
            }
            ForEach(devices) { d in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DeviceName.sanitize(d.name)).lineLimit(1).truncationMode(.tail)
                        Text(lastSeenText(d)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    Button(String(localized: "Delete")) { delete(d) }
                }
            }
            if let error {
                Text("⚠︎ " + truncatedName(error, max: 50)).foregroundColor(.red).font(.caption).lineLimit(1).truncationMode(.tail)
            }
        }
        .padding(20)
        .frame(width: 400, alignment: .leading)
        .onAppear(perform: reload)
    }

    private func reload() { devices = model.trust.all() }

    private func lastSeenText(_ d: TrustedDevice) -> String {
        guard let t = d.lastSeen else { return String(localized: "Never connected") }
        return String(format: String(localized: "Last connected: %@"),
                      t.formatted(date: .abbreviated, time: .shortened))
    }

    private func delete(_ d: TrustedDevice) {
        do {
            try model.revokeDevice?(d.id)
            error = nil
        } catch {
            self.error = String(format: String(localized: "Could not delete: %@"), error.localizedDescription)
        }
        reload()
    }
}
