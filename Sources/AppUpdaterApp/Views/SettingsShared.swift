import SwiftUI
import AppUpdaterCore

extension AppState {
    /// Binding into AppPreferences that persists on every write.
    func prefBinding<T>(_ keyPath: WritableKeyPath<AppPreferences, T>) -> Binding<T> {
        Binding(
            get: { self.preferences[keyPath: keyPath] },
            set: { newValue in
                self.preferences[keyPath: keyPath] = newValue
                self.persistPreferences()
            })
    }
}

struct SettingsPaneHeader: View {
    let title: String
    let subtitle: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Done") { onClose() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(16)
    }
}

struct SettingsPaneFooter: View {
    let onClose: () -> Void
    var body: some View {
        HStack {
            Spacer()
            Button("Done") { onClose() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(12)
    }
}
