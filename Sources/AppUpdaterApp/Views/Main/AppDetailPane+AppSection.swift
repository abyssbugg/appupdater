import SwiftUI
import AppKit
import AppUpdaterCore

extension AppDetailContent {
    // MARK: - What's New

    func whatsNewSection(_ resolved: UpdateInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            DetailSectionHeading(title: "What's New")
            if let date = resolved.releaseDate {
                Text(relativeDateText(date))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
            if let notes = releaseNotesText(resolved) {
                Text(attributedReleaseNotes(notes))
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(UpdatestTheme.cardBackground))
            } else if let url = resolved.releaseNotesURL, resolved.source != .cask {
                ReleaseNotesURLView(url: url)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No Release Notes Available")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                    Text("The developer did not provide release notes for this update source.")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(UpdatestTheme.cardBackground))
            }
            if let websiteURL {
                Button {
                    appState.openURL(websiteURL)
                } label: {
                    Text("Visit " + row.app.name + "'s Website")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UpdatestTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    func relativeDateText(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        let raw = formatter.localizedString(for: date, relativeTo: Date())
        return raw.capitalized
    }

    func attributedReleaseNotes(_ notes: String) -> AttributedString {
        var result = AttributedString()
        let lines = notes.components(separatedBy: "\n")
        for (index, raw) in lines.enumerated() {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("### ") {
                line = "**" + String(line.dropFirst(4)) + "**"
            } else if line.hasPrefix("## ") {
                line = "**" + String(line.dropFirst(3)) + "**"
            } else if line.hasPrefix("# ") {
                line = "**" + String(line.dropFirst(2)) + "**"
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                line = "• " + String(line.dropFirst(2))
            } else if line.hasPrefix("> ") {
                line = String(line.dropFirst(2))
            }
            let inline = (try? AttributedString(
                markdown: line,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                ?? AttributedString(line)
            result.append(inline)
            if index < lines.count - 1 {
                result.append(AttributedString("\n"))
            }
        }
        return result
    }

    func releaseNotesText(_ info: UpdateInfo) -> String? {
        guard info.source != .cask else { return nil }
        guard let notes = info.releaseNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty else {
            return nil
        }
        if notes.lowercased().hasPrefix("http://") || notes.lowercased().hasPrefix("https://") {
            return nil
        }
        return notes
    }

    // MARK: - App section

    var appSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            DetailSectionHeading(title: "App")
            Text("Properties")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(UpdatestTheme.primaryText)
            propertiesCard
            if appState.preferences.showSecurityInfo {
                Text("Security")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                securityCard
            }
            Text("Permissions")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(UpdatestTheme.primaryText)
            permissionsSection
            if appState.preferences.showNotes || row.updateAvailable {
                Text("Notes")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                notesSection
            }
            bottomLinks
            if showDebugInfo {
                debugInfoCard
            }
        }
    }

    var propertiesCard: some View {
        DetailCard {
            DetailRow(label: "Version", value: row.app.shortVersion ?? "Not provided",
                      valueColor: row.app.shortVersion == nil ? UpdatestTheme.secondaryText : UpdatestTheme.primaryText)
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Build", value: buildText,
                      valueColor: buildText == "Not provided" ? UpdatestTheme.secondaryText : UpdatestTheme.primaryText)
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Bundle Identifier", value: row.app.bundleIdentifier)
            Divider().overlay(UpdatestTheme.divider)
            DetailLinkRow(label: "Path", value: row.app.path) {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: row.app.path)])
            }
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(
                label: "Architecture",
                value: architectureText ?? "Unknown",
                valueColor: architectureText == nil ? UpdatestTheme.secondaryText : UpdatestTheme.primaryText,
                info: "Architectures declared by the app's main Mach-O executable header.")
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Minimum macOS", value: row.app.minimumSystemVersion ?? "Not specified",
                      valueColor: row.app.minimumSystemVersion == nil ? UpdatestTheme.secondaryText : UpdatestTheme.primaryText)
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Installed", value: installedDateText,
                      valueColor: installedDate == nil ? UpdatestTheme.secondaryText : UpdatestTheme.primaryText)
            Divider().overlay(UpdatestTheme.divider)
            if let websiteURL {
                DetailLinkRow(label: "Developer", value: developerText(for: websiteURL)) {
                    appState.openURL(websiteURL)
                }
            } else {
                DetailRow(label: "Developer", value: "Not provided", valueColor: UpdatestTheme.secondaryText)
            }
        }
    }

    var buildText: String {
        if let build = row.app.bundleVersion, !build.isEmpty { return build }
        return "Not provided"
    }

    var installedDateText: String {
        guard let installedDate else { return "Unknown" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: installedDate)
    }

    func developerText(for url: URL) -> String {
        guard let host = url.host, !host.isEmpty else { return url.absoluteString }
        if host.hasPrefix("www.") { return String(host.dropFirst(4)) }
        return host
    }

    var securityCard: some View {
        DetailCard {
            if let report = glue.securityReports[row.app.path] {
                securityRows(report)
            } else if glue.securityInFlight.contains(row.app.path) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Inspecting signature…")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                    Spacer()
                }
                .padding(.vertical, 12)
            } else {
                HStack(spacing: 8) {
                    Text("Security information unavailable")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                    Spacer()
                    Button("Inspect") {
                        Task { await glue.inspectSecurity(appPath: row.app.path) }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
                }
                .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    func securityRows(_ report: SecReport) -> some View {
        if showSecurityDetails {
            DetailRow(label: "App Sandbox", value: sandboxText(report), info: "Whether the app claims the App Sandbox entitlement.")
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Hardening", value: hardeningText(report), info: "Whether the app's code signature enables the hardened runtime.")
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Notarization", value: notarizationText(report), info: "Derived from the notarization ticket and Gatekeeper assessment.")
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Gatekeeper", value: gatekeeperText(report), info: "Gatekeeper's assessment of the app.")
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Signed By", value: signedByText(report), info: "The first signing authority reported by codesign.")
            Divider().overlay(UpdatestTheme.divider)
            DetailRow(label: "Certificate", value: certificateText(report), info: "Strict codesign verification result.")
        } else {
            DetailRow(label: "Security", value: "Details hidden", valueColor: UpdatestTheme.secondaryText)
        }
        Divider().overlay(UpdatestTheme.divider)
        Button {
            showSecurityDetails.toggle()
        } label: {
            Text(showSecurityDetails ? "Hide Details" : "Show Details")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UpdatestTheme.accent)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
    }

    func sandboxText(_ report: SecReport) -> String {
        switch report.sandboxed {
        case true: return "Enabled"
        case false: return "Disabled"
        case nil: return "Unknown"
        }
    }

    func hardeningText(_ report: SecReport) -> String {
        switch report.hardenedRuntime {
        case true: return "Enabled"
        case false: return "Disabled"
        case nil: return "Unknown"
        }
    }

    func notarizationText(_ report: SecReport) -> String {
        if let ticket = report.notarizationTicket, !ticket.isEmpty { return "Granted" }
        switch report.gatekeeperAssessment {
        case .accepted: return "Granted"
        case .rejected: return "Not Granted"
        case .unknown: return "Unknown"
        }
    }

    func gatekeeperText(_ report: SecReport) -> String {
        if let source = report.gatekeeperSource, !source.isEmpty {
            if source.localizedCaseInsensitiveContains("Notarized Developer ID") { return "Developer ID" }
            if source.localizedCaseInsensitiveContains("Apple System") { return "App Store" }
            if source.localizedCaseInsensitiveContains("Developer ID") { return "Developer ID" }
            if source.localizedCaseInsensitiveContains("Mac App Store") { return "App Store" }
            return source
        }
        switch report.gatekeeperAssessment {
        case .accepted: return "Accepted"
        case .rejected: return "Rejected"
        case .unknown: return "Unknown"
        }
    }

    func signedByText(_ report: SecReport) -> String {
        guard let authority = report.signatureAuthorities.first, !authority.isEmpty else {
            return report.signaturePresent == false ? "Not signed" : "Unknown"
        }
        let prefixes = [
            "Developer ID Application: ",
            "Developer ID Installer: ",
            "Apple Development: ",
            "Apple Distribution: ",
            "Mac Developer: ",
            "3rd Party Mac Developer Application: ",
        ]
        for prefix in prefixes where authority.hasPrefix(prefix) {
            return String(authority.dropFirst(prefix.count))
        }
        return authority
    }

    func certificateText(_ report: SecReport) -> String {
        switch report.codesignValid {
        case true: return "Valid"
        case false: return "Invalid"
        case nil: return "Unknown"
        }
    }

    var permissionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            let permissions = mergedPermissions
            if permissions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No Permissions Detected")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    Text("This app doesn't declare any special permissions, or permission information isn't available.")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                PermissionFlowLayout(spacing: 8) {
                    ForEach(permissions) { permission in
                        HStack(spacing: 5) {
                            Image(systemName: permission.symbol)
                                .font(.system(size: 11, weight: .medium))
                            Text(permission.title)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(UpdatestTheme.primaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(UpdatestTheme.buttonBackground))
                        .help(permission.detail)
                    }
                }
                Text(row.app.name + " may request access to these system features in order to function properly.")
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var mergedPermissions: [AppPermission] {
        let declared = appState.permissions(for: row)
        guard let report = glue.securityReports[row.app.path] else { return declared }
        var result = PermissionsService.entitlementPermissions(keys: report.entitlementKeys)
        for permission in declared where !result.contains(where: { $0.id == permission.id }) {
            result.append(permission)
        }
        return result
    }

    var notesSection: some View {
        ZStack(alignment: .topLeading) {
            if noteDraft.isEmpty {
                Text("Add a note (license key, reminder, etc.)")
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.tertiaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $noteDraft)
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.primaryText)
                .scrollContentBackground(.hidden)
                .padding(4)
        }
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UpdatestTheme.buttonBackground))
    }

    var bottomLinks: some View {
        HStack(spacing: 18) {
            Button {
                reportIssue()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle")
                    Text("Report an Issue")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UpdatestTheme.accent)
            }
            .buttonStyle(.plain)
            Button {
                showDebugInfo.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle")
                    Text("Show Debug Info")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UpdatestTheme.accent)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    var debugInfoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Debug Info")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Spacer()
                Button("Copy") {
                    appState.copyDebugInfo(for: row)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UpdatestTheme.accent)
            }
            Text(appState.debugInfo(for: row))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    func reportIssue() {
        let debug = appState.debugInfo(for: row)
        let title = "Issue with " + row.app.name
        var components = URLComponents(string: "https://github.com/abyssbugg/appupdater/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "body", value: "\n\n---\n" + debug),
        ]
        if let url = components?.url {
            appState.openURL(url)
        }
    }
}
