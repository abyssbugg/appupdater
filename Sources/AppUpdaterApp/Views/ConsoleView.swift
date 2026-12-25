import SwiftUI
import AppKit
import AppUpdaterCore

/// Non-interactive console log (Updatest parity): copy, clear, save to file,
/// stop saving, reveal in Finder.
struct ConsoleView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void
    @State private var entries: [ConsoleLogEntry] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Console", systemImage: "terminal")
                    .font(.title3.weight(.semibold))
                Spacer()
                Button("Copy") { appState.copyConsoleLog() }
                Button("Clear") {
                    appState.clearConsole()
                    entries = []
                }
                if appState.consoleSaving {
                    Button("Stop Saving") { appState.stopSavingConsoleLog() }
                } else {
                    Button("Save to File…") { saveToFile() }
                }
                Button("Show in Finder") { appState.openLogsFolder() }
                Button("Done") { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()
            if entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "terminal").font(.system(size: 36)).foregroundStyle(.tertiary)
                    Text("No console output yet.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(entries) { entry in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 78, alignment: .leading)
                                    Text(entry.level.rawValue.uppercased())
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(color(for: entry.level))
                                        .frame(width: 42, alignment: .leading)
                                    Text(entry.message)
                                        .font(.caption.monospaced())
                                        .textSelection(.enabled)
                                    Spacer(minLength: 0)
                                }
                                .id(entry.id)
                            }
                        }
                        .padding(12)
                    }
                    .onChange(of: entries.count) { _, _ in
                        if let last = entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            if let url = appState.consoleLogURL, appState.consoleSaving {
                Divider()
                Text("Saving logs to " + url.path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(6)
            }
        }
        .frame(minWidth: 760, minHeight: 460)
        .onAppear { entries = appState.consoleLog.snapshot() }
        .onChange(of: appState.consoleRevision) { _, _ in
            entries = appState.consoleLog.snapshot()
        }
    }

    private func color(for level: ConsoleLogLevel) -> Color {
        switch level {
        case .debug: return .secondary
        case .info: return .blue
        case .warn: return .orange
        case .error: return .red
        }
    }

    private func saveToFile() {
        let panel = NSSavePanel()
        panel.title = "Save Console Logs"
        panel.nameFieldStringValue = "AppUpdater-" + ISO8601DateFormatter().string(from: Date()) + ".log"
        panel.allowedContentTypes = [.plainText]
        if panel.runModal() == .OK, let url = panel.url {
            appState.saveConsoleLog(to: url)
        }
    }
}

/// Inline non-interactive console panel (Updatest parity): toggled by the
/// footer terminal icon, sits above the footer inside the list pane, and
/// never pops out as a modal sheet.
struct ConsolePanelView: View {
    @EnvironmentObject private var appState: AppState
    @State private var entries: [ConsoleLogEntry] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button {
                    saveToFile()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(.plain)
                .help("Save the console's logs, and everything logged from now on, to a file")
                Button {
                    appState.copyConsoleLog()
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.plain)
                .help("Copy console log output to clipboard")
                Button {
                    appState.clearConsole()
                    entries = []
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .help("Clear console log output")
            }
            .font(.system(size: 12))
            .foregroundStyle(UpdatestTheme.secondaryText)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 4)
            if entries.isEmpty {
                Text("No console output yet.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(entries) { entry in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                        .foregroundStyle(UpdatestTheme.secondaryText)
                                        .frame(width: 72, alignment: .leading)
                                    Text(entry.message)
                                        .foregroundStyle(color(for: entry.level))
                                        .textSelection(.enabled)
                                    Spacer(minLength: 0)
                                }
                                .font(.system(size: 11, design: .monospaced))
                                .id(entry.id)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                    }
                    .onChange(of: entries.count) { _, _ in
                        if let last = entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .background(Color.black)
        .onAppear { entries = appState.consoleLog.snapshot() }
        .onChange(of: appState.consoleRevision) { _, _ in
            entries = appState.consoleLog.snapshot()
        }
    }

    private func color(for level: ConsoleLogLevel) -> Color {
        switch level {
        case .debug: return UpdatestTheme.secondaryText
        case .info: return UpdatestTheme.primaryText
        case .warn: return .orange
        case .error: return .red
        }
    }

    private func saveToFile() {
        let panel = NSSavePanel()
        panel.title = "Save Console Logs"
        panel.nameFieldStringValue = "AppUpdater-" + ISO8601DateFormatter().string(from: Date()) + ".log"
        panel.allowedContentTypes = [.plainText]
        if panel.runModal() == .OK, let url = panel.url {
            appState.saveConsoleLog(to: url)
        }
    }
}
