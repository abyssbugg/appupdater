import SwiftUI
import AppKit

struct SettingsAboutView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "About",
                subtitle: "Appver",
                onClose: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 42))
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Appver").font(.title.weight(.semibold))
                            Text("Version " + version + " (" + build + ")").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Text("A macOS app updater: verified downloads, backups, atomic swaps, and receipts, "
                         + "with serverless discovery (Homebrew catalog, Sparkle, App Store, GitHub, "
                         + "Electron, vendor APIs, and an optional community feed).")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 8) {
                        Link("Project Repository", destination: URL(string: "https://github.com/abyssbugg/appver")!)
                        Link("README and Documentation", destination: URL(string: "https://github.com/abyssbugg/appver/blob/main/README.md")!)
                        Link("Report an Issue", destination: URL(string: "https://github.com/abyssbugg/appver/issues")!)
                    }
                    .font(.callout)
                    Divider()
                    Text("Acknowledgements").font(.headline)
                    Text("Sparkle 2.10.1 (self-update only). Homebrew, mas, and the public data sources are used through their documented interfaces.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Divider()
                    HStack {
                        Button("Show Welcome Tour") { appState.showWelcomeTourNow() }
                        Button("Open Console") { appState.showConsole = true }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 540, minHeight: 480)
    }
}
