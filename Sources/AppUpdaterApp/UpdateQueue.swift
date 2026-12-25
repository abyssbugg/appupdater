import Foundation
import SwiftUI
import AppUpdaterCore

/// Compact queue panel shown above the list footer while updates are queued
/// or running. Completed items stay visible until the user clears them.
struct UpdateQueuePanel: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        if !appState.updateQueue.isEmpty {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("Update Queue")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    if appState.updateQueueRunning {
                        ProgressView().controlSize(.small)
                    }
                    Spacer(minLength: 8)
                    Button("Clear Finished") {
                        appState.clearFinishedUpdateQueue()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
                    .disabled(!appState.updateQueue.items.contains(where: \.isFinished))
                    .opacity(appState.updateQueue.items.contains(where: \.isFinished) ? 1 : 0.45)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                ForEach(appState.updateQueue.items) { item in
                    HStack(spacing: 8) {
                        Image(systemName: symbol(for: item.state))
                            .font(.system(size: 11))
                            .foregroundStyle(color(for: item.state))
                            .frame(width: 14)
                        Text(item.name)
                            .font(.system(size: 12))
                            .foregroundStyle(UpdatestTheme.primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(statusText(item))
                            .font(.system(size: 11))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                }
            }
            .padding(.bottom, 4)
            .background(UpdatestTheme.footerBackground)
            .overlay(alignment: .top) {
                Rectangle().fill(UpdatestTheme.divider).frame(height: 1)
            }
        }
    }

    private func symbol(for state: UpdateQueueItem.State) -> String {
        switch state {
        case .queued: return "clock"
        case .running: return "arrow.down.circle"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .staged: return "terminal.fill"
        }
    }

    private func color(for state: UpdateQueueItem.State) -> Color {
        switch state {
        case .queued: return UpdatestTheme.secondaryText
        case .running: return UpdatestTheme.accent
        case .completed: return .green
        case .failed: return .orange
        case .staged: return UpdatestTheme.accent
        }
    }

    private func statusText(_ item: UpdateQueueItem) -> String {
        switch item.state {
        case .queued: return "Waiting — it'll start once the updates ahead of it finish."
        case .running: return "Updating…"
        case .completed: return item.message ?? "Updated"
        case .failed: return item.message ?? "Failed"
        case .staged: return item.message ?? "Command staged and copied"
        }
    }
}
