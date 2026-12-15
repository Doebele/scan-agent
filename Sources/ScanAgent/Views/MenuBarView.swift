import SwiftUI
import AppKit

struct MenuBarView: View {
    /// Nur für Screenshots: aufgeklappte Vorschläge je Dateiname.
    var demoSuggestions: [String: [String]] = [:]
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
                counter(L("Eingang"), agent.inputCount, folder: settings.inputFolder)
                counter(L("Done"), agent.doneCount, folder: settings.doneFolder)
                counter(L("Failed"), agent.failedCount, folder: settings.failedFolder)
            }

            Divider()

            // Fehler der letzten 24 Stunden
            ForEach(recentErrors) { HistoryRow(entry: $0) }

            // Alle Dokumente im Done-Ordner
            Text(L("Dokumente in Done (%ld)", agent.doneFiles.count)).font(.caption).foregroundStyle(.secondary)
            if agent.doneFiles.isEmpty {
                Text(L("Noch keine Dokumente")).font(.callout).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(agent.doneFiles) { DoneRow(file: $0, demoSuggestions: demoSuggestions[$0.name] ?? []) }
                    }
                }
                // Im Menüleisten-Fenster braucht die ScrollView eine feste Höhe, sonst bleibt sie leer.
                .frame(height: min(CGFloat(agent.doneFiles.count) * 50 + 8, 400))
            }

            Divider()

            // Aktionen
            HStack {
                Button(agent.isPaused ? L("Fortsetzen") : L("Pausieren")) { agent.isPaused.toggle() }
                Button(L("Jetzt prüfen")) { agent.scan() }.disabled(agent.isPaused)
                Spacer()
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: { Image(systemName: "gearshape") }
                    .help(L("Einstellungen"))
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .help(L("Beenden"))
            }
        }
        .padding(14)
        .frame(width: 400)
        .onAppear { agent.refreshDoneFiles() }
        .background(WindowAnchor())
    }

    private var recentErrors: [HistoryEntry] {
        agent.history.filter { $0.error != nil && $0.date > Date().addingTimeInterval(-86_400) }.prefix(3).map { $0 }
    }

    private var modelLabel: String {
        let m = settings.currentModel
        return m.isEmpty ? L("%@ · kein Modell gewählt", settings.provider.label) : "\(settings.provider.label) · \(m)"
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
                Text(verbatim: "\(count)").font(.title3.monospacedDigit().bold())
                Text(title).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help(L("Ordner %@ öffnen", title))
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
                    Text(verbatim: "\(size(entry.sizeBefore)) → \(size(entry.sizeAfter)) · \(entry.compression)")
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

/// Eine Datei im Done-Ordner: anzeigen, neue Namensvorschläge holen, umbenennen.
struct DoneRow: View {
    @EnvironmentObject private var agent: AgentController
    @EnvironmentObject private var settings: AppSettings
    let file: DoneFile

    @State private var expanded: Bool
    @State private var loading = false
    @State private var suggestions: [String]
    @State private var customName = ""
    @State private var message: String?

    init(file: DoneFile, demoSuggestions: [String] = []) {
        self.file = file
        _suggestions = State(initialValue: demoSuggestions)
        _expanded = State(initialValue: !demoSuggestions.isEmpty)
        _customName = State(initialValue: demoSuggestions.isEmpty ? "" : file.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "doc.text.fill").foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.name).font(.callout).lineLimit(2)
                    Text(details).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 4)
                Button { NSWorkspace.shared.open(file.url) } label: { Image(systemName: "eye") }
                    .buttonStyle(.borderless).help(L("Öffnen"))
                Button {
                    expanded.toggle()
                    if expanded { customName = file.name; if suggestions.isEmpty { load() } }
                } label: { Image(systemName: expanded ? "chevron.up" : "sparkles") }
                    .buttonStyle(.borderless).help(L("Andere Namen vorschlagen"))
            }

            if expanded {
                VStack(alignment: .leading, spacing: 5) {
                    if loading {
                        HStack { ProgressView().controlSize(.small); Text(L("KI denkt nach …")).font(.caption) }
                    }
                    ForEach(suggestions, id: \.self) { s in
                        Button { apply(s) } label: {
                            Label(s, systemImage: "arrow.right.circle").font(.caption).lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.borderless)
                        .help(L("Datei so umbenennen"))
                    }
                    HStack(spacing: 4) {
                        TextField(L("Eigener Name"), text: $customName).textFieldStyle(.roundedBorder).font(.caption)
                            .onSubmit { apply(customName) }
                        Button(L("Umbenennen")) { apply(customName) }.controlSize(.small)
                    }
                    HStack {
                        Button(L("Neue Vorschläge")) { load() }.controlSize(.small).disabled(loading)
                        ModelMenu().controlSize(.small)
                        if let message { Text(message).font(.caption2).foregroundStyle(.red).lineLimit(2) }
                    }
                }
                .padding(.leading, 22)
            }
        }
        .padding(6)
        .background(expanded ? AnyShapeStyle(.quaternary.opacity(0.4)) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 6))
    }

    private var details: String {
        var parts = [file.date.formatted(date: .abbreviated, time: .shortened),
                     ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file)]
        if let c = file.entry?.compression, !c.isEmpty { parts.append(c) }
        return parts.joined(separator: " · ")
    }

    private func load() {
        loading = true
        message = nil
        Task {
            do {
                suggestions = try await agent.newSuggestions(for: file)
                if suggestions.isEmpty { message = L("Keine neuen Vorschläge.") }
            } catch {
                message = error.localizedDescription
            }
            loading = false
        }
    }

    private func apply(_ name: String) {
        if let error = agent.rename(file, to: name) {
            message = error
        } else {
            expanded = false
            suggestions = []
        }
    }
}

/// Schnelles Umschalten des KI-Modells: alle Anbieter, für die schon ein Modell gewählt ist.
struct ModelMenu: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu {
            ForEach(options, id: \.provider.id) { option in
                Button {
                    settings.providerID = option.provider.id
                } label: {
                    if option.provider.id == settings.providerID {
                        Label("\(option.provider.label) · \(option.model)" as String, systemImage: "checkmark")
                    } else {
                        Text(verbatim: "\(option.provider.label) · \(option.model)")
                    }
                }
            }
            Divider()
            Button(L("Weitere Modelle in den Einstellungen …")) {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
        } label: {
            Label(settings.currentModel.isEmpty ? L("Modell") : settings.currentModel, systemImage: "cpu")
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(L("KI-Modell wechseln"))
    }

    private var options: [(provider: AIProvider, model: String)] {
        AIProvider.all.compactMap { p in
            guard let m = settings.models[p.id], !m.isEmpty else { return nil }
            if p.needsKey && Keychain.get(p.id) == nil { return nil }
            return (p, m)
        }
    }
}
