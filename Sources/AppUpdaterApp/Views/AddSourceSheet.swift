import SwiftUI
import AppUpdaterCore

/// Updatest's "Where to Check for Updates" sheet (AddManualSourceView):
/// one app, one source (Homebrew Cask or GitHub Repository), confirmation
/// before saving, and an honest note that the user downloads/installs the
/// update themselves.
struct AddSourceSheet: View {
    let app: InstalledApp
    let store: ManualSourceStore
    var onChange: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var kind: Kind = .cask
    @State private var field = ""
    @State private var confirm = false
    @State private var errorLine: String?

    enum Kind: String, CaseIterable, Identifiable {
        case cask
        case github

        var id: String { rawValue }
        var title: String {
            switch self {
            case .cask: return "Homebrew Cask"
            case .github: return "GitHub Repository"
            }
        }
        var fieldLabel: String {
            switch self {
            case .cask: return "Cask"
            case .github: return "GitHub Repository"
            }
        }
        var placeholder: String {
            switch self {
            case .cask: return "visual-studio-code"
            case .github: return "owner/repository"
            }
        }
        var hint: String {
            switch self {
            case .cask:
                return "Uses the cask's version without adopting the app. For a cask from another tap, adopt the app instead."
            case .github:
                return "Uses the repository's GitHub Releases. You can also paste its github.com address."
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(UpdatestTheme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Where to Check for Updates")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    Text("AppUpdater will watch this source for new versions of " + app.name
                        + ". You'll download and install them yourself.")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 0) {
                HStack {
                    Text("Source")
                        .font(.system(size: 13))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    Spacer()
                    Picker("Source", selection: $kind) {
                        ForEach(Kind.allCases) { choice in
                            Text(choice.title).tag(choice)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 190)
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                Divider().overlay(UpdatestTheme.divider)
                HStack {
                    Text(kind.fieldLabel)
                        .font(.system(size: 13))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    Spacer()
                    TextField(kind.placeholder, text: $field)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 240)
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UpdatestTheme.cardBackground))
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11))
                Text(kind.hint)
                    .font(.system(size: 11))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(UpdatestTheme.secondaryText)
            if let errorLine {
                Text(errorLine)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(SettingsGrayButtonStyle())
                Button("Save") { confirm = true }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            }
        }
        .padding(20)
        .frame(width: 480, height: 300)
        .background(SettingsStyle.background)
        .preferredColorScheme(.dark)
        .confirmationDialog(
            kind == .cask ? "Confirm Cask Source" : "Confirm GitHub Source",
            isPresented: $confirm,
            titleVisibility: .visible
        ) {
            Button("Save") { save() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(kind == .cask
                ? "'" + trimmedField + "' is the correct Homebrew cask for " + app.name
                    + "? AppUpdater will use this cask to check for updates."
                : "'" + trimmedField + "' is the correct GitHub repository for " + app.name
                    + "? AppUpdater will use this repository to check for updates.")
        }
    }

    private var trimmedField: String {
        field.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        errorLine = nil
        do {
            switch kind {
            case .cask:
                try store.add(caskPin: trimmedField, bundleID: app.bundleIdentifier)
            case .github:
                guard let ref = Self.parseGitHub(trimmedField) else {
                    errorLine = "Enter the repository as owner/repository, for example microsoft/vscode."
                    return
                }
                try store.add(githubPin: ref.owner, repo: ref.repo, bundleID: app.bundleIdentifier)
            }
            onChange?()
            dismiss()
        } catch {
            errorLine = error.localizedDescription
        }
    }

    static func parseGitHub(_ raw: String) -> (owner: String, repo: String)? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: "github.com/") {
            text = String(text[range.upperBound...])
        }
        if text.hasPrefix("http://") || text.hasPrefix("https://") {
            guard let range = text.range(of: "github.com/") else { return nil }
            text = String(text[range.upperBound...])
        }
        if text.hasSuffix(".git") { text = String(text.dropLast(4)) }
        let parts = text.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 2 else { return nil }
        let owner = parts[0]
        let repo = parts[1]
        guard !owner.isEmpty, !repo.isEmpty else { return nil }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
        guard owner.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              repo.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return (owner, repo)
    }
}
