import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("Allgemein", systemImage: "folder") }
            ProcessingSettings().tabItem { Label("Verarbeitung", systemImage: "doc.richtext") }
            AISettings().tabItem { Label("KI-Modell", systemImage: "sparkles") }
        }
        .frame(width: 560, height: 440)
    }
}

// MARK: - Allgemein

private struct GeneralSettings: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Ordner") {
                FolderRow(title: "Eingang (Scans)", path: $settings.inputFolder)
                FolderRow(title: "Fertig (Done)", path: $settings.doneFolder)
                FolderRow(title: "Fehler (Failed)", path: $settings.failedFolder)
            }
            Section("Ablauf") {
                Picker("Ordner prüfen", selection: $settings.interval) {
                    ForEach(CheckInterval.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Original nach Verarbeitung löschen (Papierkorb)", isOn: $settings.deleteOriginal)
                Toggle("Beim Anmelden starten", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = "Geht nur, wenn die App als ScanAgent.app installiert ist."
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
    }
}

private struct FolderRow: View {
    let title: String
    @Binding var path: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("Ändern …") { choose() }
            Button { NSWorkspace.shared.open(URL(fileURLWithPath: path)) } label: { Image(systemName: "arrow.up.forward.square") }
                .help("Im Finder öffnen")
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: path)
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { path = url.path }
    }
}

// MARK: - Verarbeitung

private struct ProcessingSettings: View {
    @EnvironmentObject private var settings: AppSettings

    private let example = NameSuggestion(datum: "2026-09-24", absender: "UBS Switzerland AG",
                                         art: "Kündigung", thema: "Restrukturierung")

    var body: some View {
        Form {
            Section("PDF-Komprimierung") {
                Picker("Stufe", selection: $settings.compression) {
                    ForEach(CompressionLevel.allCases) { Text($0.label).tag($0) }
                }
                if settings.compression == .custom {
                    HStack {
                        Text("Auflösung")
                        Slider(value: $settings.customDPI, in: 72...300, step: 10)
                        Text("\(Int(settings.customDPI)) dpi").monospacedDigit().frame(width: 60, alignment: .trailing)
                    }
                    HStack {
                        Text("Qualität")
                        Slider(value: $settings.customQuality, in: 0.2...1, step: 0.05)
                        Text("\(Int(settings.customQuality * 100)) %").monospacedDigit().frame(width: 60, alignment: .trailing)
                    }
                }
                Text(compressionHint).font(.caption).foregroundStyle(.secondary)
            }
            Section("Dateiname") {
                TextField("Schema", text: $settings.nameTemplate)
                Text("Platzhalter: {datum} {absender} {art} {thema}").font(.caption).foregroundStyle(.secondary)
                LabeledContent("Beispiel", value: example.fileName(template: settings.nameTemplate) + ".pdf")
                    .font(.caption)
                Button("Standard wiederherstellen") { settings.nameTemplate = AppSettings.defaultName }
            }
        }
        .formStyle(.grouped)
    }

    private var compressionHint: String {
        switch settings.compression {
        case .off: return "Datei bleibt unverändert (ohne Textebene). Paperless macht dann selbst die Texterkennung."
        case .light: return "200 dpi, Qualität 80 %. Sehr gut lesbar, größere Dateien."
        case .medium: return "150 dpi, Qualität 60 %. Guter Kompromiss (empfohlen)."
        case .strong: return "110 dpi, Qualität 45 %. Kleine Dateien, Kleingedrucktes wird unscharf."
        case .custom: return "Eigene Werte."
        }
    }
}

// MARK: - KI-Modell

private struct AISettings: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var apiKey = ""
    @State private var models: [String] = []
    @State private var loading = false
    @State private var message: String?
    @State private var messageIsError = false
    @State private var appleStatus: String?

    var body: some View {
        let provider = settings.provider
        Form {
            Section("Anbieter") {
                Picker("Anbieter", selection: $settings.providerID) {
                    Section("Lokal") {
                        ForEach(AIProvider.all.filter(\.isLocal)) { Text($0.label).tag($0.id) }
                    }
                    Section("Cloud") {
                        ForEach(AIProvider.all.filter { !$0.isLocal }) { Text($0.label).tag($0.id) }
                    }
                }
                if provider.kind == .apple {
                    Text("Läuft direkt auf dem Mac (ab macOS 26, Apple Intelligence muss eingeschaltet sein). Kostenlos und privat, versteht aber keine Bilder.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if provider.isLocal {
                    TextField("Adresse", text: Binding(
                        get: { settings.baseURLOverrides[provider.id] ?? "" },
                        set: { settings.baseURLOverrides[provider.id] = $0 }),
                        prompt: Text(provider.baseURL))
                    Text("Leer lassen für die Standardadresse.").font(.caption).foregroundStyle(.secondary)
                } else {
                    HStack {
                        SecureField("API-Key", text: $apiKey, prompt: Text(provider.keyPlaceholder))
                        Button("Speichern") {
                            Keychain.set(apiKey, for: provider.id)
                            show(apiKey.isEmpty ? "Key gelöscht." : "Key im Schlüsselbund gespeichert.")
                            Task { await loadModels() }
                        }
                    }
                    if let keyURL = provider.keyURL, let url = URL(string: keyURL) {
                        Link("API-Key erstellen ↗", destination: url).font(.caption)
                    }
                }
            }
            Section("Modell") {
                HStack {
                    Picker("Modell", selection: Binding(get: { settings.currentModel },
                                                        set: { settings.currentModel = $0 })) {
                        if settings.currentModel.isEmpty { Text("Bitte wählen").tag("") }
                        if !settings.currentModel.isEmpty && !models.contains(settings.currentModel) {
                            Text(settings.currentModel).tag(settings.currentModel)
                        }
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }
                    Button { Task { await loadModels() } } label: {
                        if loading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                    }
                    .help("Modellliste aktualisieren (z. B. nach neuer Installation in Ollama/LM Studio)")
                }
                if provider.kind == .apple {
                    if let appleStatus {
                        Label(appleStatus, systemImage: "hourglass").font(.callout).foregroundStyle(.orange)
                        Text("Prüfe in den Systemeinstellungen unter „Apple Intelligence & Siri“, ob sie eingeschaltet ist. Nach dem Einschalten lädt macOS das Modell herunter, das kann einige Minuten dauern. Diese Anzeige aktualisiert sich von selbst.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Label("Bereit", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                } else {
                    HStack {
                        Button("Bilderkennung testen") { Task { await testVision() } }
                            .disabled(settings.currentModel.isEmpty || loading)
                        Toggle("Bild der ersten Seite mitsenden", isOn: $settings.sendImageToModel)
                    }
                    Text("Der Text wird immer lokal per OCR erkannt. Das Bild hilft bei schwer lesbaren Scans, braucht aber ein Modell mit Bilderkennung.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(messageIsError ? .red : .green)
            }
        }
        .formStyle(.grouped)
        .task(id: settings.providerID) {
            apiKey = Keychain.get(settings.providerID) ?? ""
            message = nil
            models = []
            await loadModels()
            // Apple Intelligence: Bereitschaft alle 10 Sekunden prüfen, bis das Modell geladen ist.
            guard settings.provider.kind == .apple else { appleStatus = nil; return }
            while !Task.isCancelled {
                appleStatus = AppleModel.unavailableReason()
                if appleStatus == nil { break }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func client() -> AIClient {
        let p = settings.provider
        return AIClient(provider: p, baseURL: settings.baseURL(for: p), apiKey: Keychain.get(p.id),
                        model: settings.currentModel)
    }

    private func loadModels() async {
        let p = settings.provider
        if p.needsKey, Keychain.get(p.id) == nil { show("Bitte zuerst den API-Key eingeben.", error: true); return }
        loading = true
        defer { loading = false }
        do {
            models = try await client().listModels()
            if models.count == 1, settings.currentModel.isEmpty || p.kind == .apple { settings.currentModel = models[0] }
            if models.isEmpty {
                show(p.isLocal ? "Keine Modelle installiert." : "Keine Modelle gefunden.", error: true)
            } else {
                show("\(models.count) Modelle gefunden.")
            }
        } catch {
            show(p.isLocal && p.kind != .apple ? "\(p.label) ist nicht erreichbar. Läuft das Programm?" : error.localizedDescription, error: true)
        }
    }

    private func testVision() async {
        loading = true
        defer { loading = false }
        do {
            let ok = try await client().testVision()
            show(ok ? "✓ Das Modell kann Bilder lesen." : "✗ Das Modell hat das Bild nicht richtig gelesen.", error: !ok)
        } catch {
            show("✗ Kein Bild möglich: \(error.localizedDescription)", error: true)
        }
    }

    private func show(_ text: String, error: Bool = false) {
        message = text
        messageIsError = error
    }
}
