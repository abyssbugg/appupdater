import SwiftUI
import AppUpdaterCore

/// Shared per-domain temporary ignore submenu (1 Day / 1 Week / 1 Month).
struct TemporaryIgnoreMenu: View {
    let title: String
    let kind: IgnoreKind
    let target: String
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Menu(title) {
            Button("1 Day") {
                Task { await appState.addIgnore(kind: kind, target: target, durationSeconds: 86_400) }
            }
            Button("1 Week") {
                Task { await appState.addIgnore(kind: kind, target: target, durationSeconds: 7 * 86_400) }
            }
            Button("1 Month") {
                Task { await appState.addIgnore(kind: kind, target: target, durationSeconds: 30 * 86_400) }
            }
        }
    }
}
