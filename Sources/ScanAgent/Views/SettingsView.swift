import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    @State private var tab: Int

    init(tab: Int = 0) { _tab = State(initialValue: tab) }

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings().tabItem { Label(L("Allgemein"), systemImage: "folder") }.tag(0)
            ProcessingSettings().tabItem { Label(L("Verarbeitung"), systemImage: "doc.richtext") }.tag(1)
            AISettings().tabItem { Label(L("KI-Modell"), systemImage: "sparkles") }.tag(2)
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
            Section(L("Ordner")) {
                FolderRow(title: L("Eingang (Scans)"), path: $settings.inputFolder)
                FolderRow(title: L("Fertig (Done)"), path: $settings.doneFolder)
                FolderRow(title: L("Fehler (Failed)"), path: $settings.failedFolder)
            }
            Section(L("Ablauf")) {
                Picker(L("Ordner prüfen"), selection: $settings.interval) {
                    ForEach(CheckInterval.allCases) { Text($0.label).tag($0) }
                }
                Toggle(L("Original nach Verarbeitung löschen (Papierkorb)"), isOn: $settings.deleteOriginal)
                Toggle(L("Beim Anmelden starten"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = L("Geht nur, wenn die App als ScanAgent.app installiert ist.")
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
            Button(L("Ändern …")) { choose() }
            Button { NSWorkspace.shared.open(URL(fileURLWithPath: path)) } label: { Image(systemName: "arrow.up.forward.square") }
                .help(L("Im Finder öffnen"))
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
            Section(L("PDF-Komprimierung")) {
                Picker(L("Stufe"), selection: $settings.compression) {
                    ForEach(CompressionLevel.allCases) { Text($0.label).tag($0) }
                }
                if settings.compression == .custom {
                    HStack {
                        Text(L("Auflösung"))
                        Slider(value: $settings.customDPI, in: 72...300, step: 10)
                        Text(verbatim: "\(Int(settings.customDPI)) dpi").monospacedDigit().frame(width: 60, alignment: .trailing)
                    }
                    HStack {
                        Text(L("Qualität"))
                        Slider(value: $settings.customQuality, in: 0.2...1, step: 0.05)
                        Text(verbatim: "\(Int(settings.customQuality * 100)) %").monospacedDigit().frame(width: 60, alignment: .trailing)
                    }
                }
                Text(compressionHint).font(.caption).foregroundStyle(.secondary)
            }
            Section(L("Dateiname")) {
                TextField(L("Schema"), text: $settings.nameTemplate)
                Text(L("Platzhalter: {datum} {absender} {art} {thema}")).font(.caption).foregroundStyle(.secondary)
                LabeledContent(L("Beispiel"), value: example.fileName(template: settings.nameTemplate) + ".pdf")
                    .font(.caption)
                Button(L("Standard wiederherstellen")) { settings.nameTemplate = AppSettings.defaultName }
            }
        }
        .formStyle(.grouped)
    }

    private var compressionHint: String {
        switch settings.compression {
        case .off: return L("Datei bleibt unverändert (ohne Textebene). Paperless macht dann selbst die Texterkennung.")
        case .light: return L("200 dpi, Qualität 80 %. Sehr gut lesbar, größere Dateien.")
        case .medium: return L("150 dpi, Qualität 60 %. Guter Kompromiss (empfohlen).")
        case .strong: return L("110 dpi, Qualität 45 %. Kleine Dateien, Kleingedrucktes wird unscharf.")
        case .custom: return L("Eigene Werte.")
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
            Section(L("Anbieter")) {
                Picker(L("Anbieter"), selection: $settings.providerID) {
                    Section(L("Lokal")) {
                        ForEach(AIProvider.all.filter(\.isLocal)) { Text($0.label).tag($0.id) }
                    }
                    Section(L("Cloud")) {
                        ForEach(AIProvider.all.filter { !$0.isLocal }) { Text($0.label).tag($0.id) }
                    }
                }
                if provider.kind == .apple {
                    Text(L("Läuft direkt auf dem Mac (ab macOS 26, Apple Intelligence muss eingeschaltet sein). Kostenlos und privat, versteht aber keine Bilder."))
                        .font(.caption).foregroundStyle(.secondary)
                } else if provider.isLocal {
                    TextField(L("Adresse"), text: Binding(
                        get: { settings.baseURLOverrides[provider.id] ?? "" },
                        set: { settings.baseURLOverrides[provider.id] = $0 }),
                        prompt: Text(provider.baseURL))
                    Text(L("Leer lassen für die Standardadresse.")).font(.caption).foregroundStyle(.secondary)
                } else {
                    HStack {
                        SecureField(L("API-Key"), text: $apiKey, prompt: Text(provider.keyPlaceholder))
                        Button(L("Speichern")) {
                            Keychain.set(apiKey, for: provider.id)
                            show(apiKey.isEmpty ? L("Key gelöscht.") : L("Key im Schlüsselbund gespeichert."))
                            Task { await loadModels() }
                        }
                    }
                    if let keyURL = provider.keyURL, let url = URL(string: keyURL) {
                        Link(L("API-Key erstellen ↗"), destination: url).font(.caption)
                    }
                }
            }
            Section(L("Modell")) {
                HStack {
                    Picker(L("Modell"), selection: Binding(get: { settings.currentModel },
                                                        set: { settings.currentModel = $0 })) {
                        if settings.currentModel.isEmpty { Text(L("Bitte wählen")).tag("") }
                        if !settings.currentModel.isEmpty && !models.contains(settings.currentModel) {
                            Text(settings.currentModel).tag(settings.currentModel)
                        }
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }
                    Button { Task { await loadModels() } } label: {
                        if loading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                    }
                    .help(L("Modellliste aktualisieren (z. B. nach neuer Installation in Ollama/LM Studio)"))
                }
                if provider.kind == .apple {
                    if let appleStatus {
                        Label(appleStatus, systemImage: "hourglass").font(.callout).foregroundStyle(.orange)
                        Text(L("Prüfe in den Systemeinstellungen unter „Apple Intelligence & Siri“, ob sie eingeschaltet ist. Nach dem Einschalten lädt macOS das Modell herunter, das kann einige Minuten dauern. Diese Anzeige aktualisiert sich von selbst."))
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Label(L("Bereit"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                } else {
                    HStack {
                        Button(L("Bilderkennung testen")) { Task { await testVision() } }
                            .disabled(settings.currentModel.isEmpty || loading)
                        Toggle(L("Bild der ersten Seite mitsenden"), isOn: $settings.sendImageToModel)
                    }
                    Text(L("Der Text wird immer lokal per OCR erkannt. Das Bild hilft bei schwer lesbaren Scans, braucht aber ein Modell mit Bilderkennung."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(messageIsError ? .red : .green)
            }
        }
        .formStyle(.grouped)
        .task(id: settings.providerID) {
            guard !AppSettings.demoMode else { return }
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
        if p.needsKey, Keychain.get(p.id) == nil { show(L("Bitte zuerst den API-Key eingeben."), error: true); return }
        loading = true
        defer { loading = false }
        do {
            models = try await client().listModels()
            if models.count == 1, settings.currentModel.isEmpty || p.kind == .apple { settings.currentModel = models[0] }
            if models.isEmpty {
                show(p.isLocal ? L("Keine Modelle installiert.") : L("Keine Modelle gefunden."), error: true)
            } else {
                show(L("%ld Modelle gefunden.", models.count))
            }
        } catch {
            show(p.isLocal && p.kind != .apple ? L("%@ ist nicht erreichbar. Läuft das Programm?", p.label) : error.localizedDescription, error: true)
        }
    }

    private func testVision() async {
        loading = true
        defer { loading = false }
        do {
            let ok = try await client().testVision()
            show(ok ? L("✓ Das Modell kann Bilder lesen.") : L("✗ Das Modell hat das Bild nicht richtig gelesen."), error: !ok)
        } catch {
            show(L("✗ Kein Bild möglich: %@", error.localizedDescription), error: true)
        }
    }

    private func show(_ text: String, error: Bool = false) {
        message = text
        messageIsError = error
    }
}
