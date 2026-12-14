import SwiftUI
import AppKit

struct MenuBarView: View {
    @EnvironmentObject private var agent: AgentController
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Status
            HStack(spacing: 8) {
                Circle().fill(statusColor).frame(width: 9, height: 9)
                Text(agent.status.label).font(.headline).lineLimit(2)
            }
            Label(modelLabel, systemImage: settings.provider.isLocal ? "desktopcomputer" : "cloud")
                .font(.caption).foregroundStyle(.secondary)

            // Zähler
            HStack(spacing: 6) {
                counter("Eingang", agent.inputCount, folder: settings.inputFolder)
                counter("Done", agent.doneCount, folder: settings.doneFolder)
                counter("Failed", agent.failedCount, folder: settings.failedFolder)
            }

            Divider()

            // Letzte Dokumente
            Text("Zuletzt verarbeitet").font(.caption).foregroundStyle(.secondary)
            if agent.history.isEmpty {
                Text("Noch keine Dokumente").font(.callout).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(agent.history.prefix(10)) { HistoryRow(entry: $0) }
                    }
                }
                .frame(maxHeight: 260)
            }

            Divider()

            // Aktionen
            HStack {
                Button(agent.isPaused ? "Fortsetzen" : "Pausieren") { agent.isPaused.toggle() }
                Button("Jetzt prüfen") { agent.scan() }.disabled(agent.isPaused)
                Spacer()
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: { Image(systemName: "gearshape") }
                    .help("Einstellungen")
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .help("Beenden")
            }
        }
        .padding(14)
        .frame(width: 360)
    }

    private var modelLabel: String {
        let m = settings.currentModel
        return m.isEmpty ? "\(settings.provider.label) · kein Modell gewählt" : "\(settings.provider.label) · \(m)"
    }

    private var statusColor: Color {
        switch agent.status {
        case .idle: return .green
        case .working: return .blue
        case .paused: return .orange
        case .error: return .red
        }
    }

    private func counter(_ title: String, _ count: Int, folder: String) -> some View {
        Button {
            NSWorkspace.shared.open(URL(fileURLWithPath: folder))
        } label: {
            VStack(spacing: 2) {
                Text("\(count)").font(.title3.monospacedDigit().bold())
                Text(title).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help("\(title)-Ordner öffnen")
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .foregroundStyle(entry.succeeded ? .green : .red)
                Text(entry.finalName ?? entry.originalName).font(.callout).lineLimit(2)
            }
            Group {
                if let error = entry.error {
                    Text(error).foregroundStyle(.red)
                } else {
                    Text("\(size(entry.sizeBefore)) → \(size(entry.sizeAfter)) · \(entry.compression)")
                }
                Text(entry.date.formatted(date: .abbreviated, time: .shortened) + " · " + entry.model)
            }
            .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            .padding(.leading, 22)
        }
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
