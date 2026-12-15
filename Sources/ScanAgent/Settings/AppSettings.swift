import Foundation
import Combine

/// Wie oft der Eingangsordner geprüft wird.
enum CheckInterval: Int, CaseIterable, Identifiable, Codable {
    case immediate = 0
    case fiveMinutes = 300
    case tenMinutes = 600
    case thirtyMinutes = 1800
    case hourly = 3600

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .immediate: return L("Sofort (bei neuer Datei)")
        case .fiveMinutes: return L("Alle 5 Minuten")
        case .tenMinutes: return L("Alle 10 Minuten")
        case .thirtyMinutes: return L("Alle 30 Minuten")
        case .hourly: return L("Jede Stunde")
        }
    }
}

/// Stufen der PDF-Komprimierung.
enum CompressionLevel: String, CaseIterable, Identifiable, Codable {
    case off, light, medium, strong, custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return L("Aus")
        case .light: return L("Leicht")
        case .medium: return L("Mittel")
        case .strong: return L("Stark")
        case .custom: return L("Eigene")
        }
    }

    /// Auflösung (dpi) und JPEG-Qualität (0…1) der Stufe.
    func parameters(customDPI: Double, customQuality: Double) -> (dpi: Double, quality: Double)? {
        switch self {
        case .off: return nil
        case .light: return (200, 0.80)
        case .medium: return (150, 0.60)
        case .strong: return (110, 0.45)
        case .custom: return (customDPI, customQuality)
        }
    }
}

/// Alle Einstellungen der App. Gespeichert in UserDefaults (API-Keys liegen im Schlüsselbund).
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var inputFolder: String { didSet { save(inputFolder, "inputFolder") } }
    @Published var doneFolder: String { didSet { save(doneFolder, "doneFolder") } }
    @Published var failedFolder: String { didSet { save(failedFolder, "failedFolder") } }
    @Published var interval: CheckInterval { didSet { save(interval.rawValue, "interval") } }
    @Published var compression: CompressionLevel { didSet { save(compression.rawValue, "compression") } }
    @Published var customDPI: Double { didSet { save(customDPI, "customDPI") } }
    @Published var customQuality: Double { didSet { save(customQuality, "customQuality") } }
    @Published var nameTemplate: String { didSet { save(nameTemplate, "nameTemplate") } }
    @Published var deleteOriginal: Bool { didSet { save(deleteOriginal, "deleteOriginal") } }
    @Published var sendImageToModel: Bool { didSet { save(sendImageToModel, "sendImageToModel") } }
    @Published var providerID: String { didSet { save(providerID, "providerID") } }
    /// Gewähltes Modell je Anbieter.
    @Published var models: [String: String] { didSet { save(models, "models") } }
    /// Eigene Adresse je Anbieter (z. B. Ollama auf einem anderen Rechner).
    @Published var baseURLOverrides: [String: String] { didSet { save(baseURLOverrides, "baseURLOverrides") } }

    static let defaultName = "{datum}_{absender}_{art}_{thema}"

    private init() {
        let scan = (NSHomeDirectory() as NSString).appendingPathComponent("Documents/HP Scan")
        inputFolder = defaults.string(forKey: "inputFolder") ?? scan
        doneFolder = defaults.string(forKey: "doneFolder") ?? (scan as NSString).appendingPathComponent("Done")
        failedFolder = defaults.string(forKey: "failedFolder") ?? (scan as NSString).appendingPathComponent("Failed")
        interval = CheckInterval(rawValue: defaults.object(forKey: "interval") as? Int ?? 0) ?? .immediate
        compression = CompressionLevel(rawValue: defaults.string(forKey: "compression") ?? "") ?? .medium
        customDPI = defaults.object(forKey: "customDPI") as? Double ?? 150
        customQuality = defaults.object(forKey: "customQuality") as? Double ?? 0.6
        nameTemplate = defaults.string(forKey: "nameTemplate") ?? Self.defaultName
        deleteOriginal = defaults.object(forKey: "deleteOriginal") as? Bool ?? true
        sendImageToModel = defaults.object(forKey: "sendImageToModel") as? Bool ?? false
        providerID = defaults.string(forKey: "providerID") ?? "ollama"
        models = defaults.dictionary(forKey: "models") as? [String: String] ?? [:]
        baseURLOverrides = defaults.dictionary(forKey: "baseURLOverrides") as? [String: String] ?? [:]
    }

    /// Demo-Modus für Screenshots: nichts speichern, keine echten Ordner anfassen.
    nonisolated(unsafe) static var demoMode = false

    private func save(_ value: Any, _ key: String) {
        guard !Self.demoMode else { return }
        defaults.set(value, forKey: key)
    }

    var provider: AIProvider { AIProvider.find(providerID) }

    var currentModel: String {
        get { models[providerID] ?? "" }
        set { models[providerID] = newValue }
    }

    func baseURL(for provider: AIProvider) -> String {
        let custom = baseURLOverrides[provider.id]?.trimmingCharacters(in: .whitespaces) ?? ""
        return custom.isEmpty ? provider.baseURL : custom
    }

    /// Momentaufnahme für die Verarbeitung im Hintergrund.
    func snapshot() -> ProcessingConfig {
        let p = provider
        return ProcessingConfig(
            doneFolder: URL(fileURLWithPath: doneFolder),
            failedFolder: URL(fileURLWithPath: failedFolder),
            compression: compression,
            compressionParams: compression.parameters(customDPI: customDPI, customQuality: customQuality),
            nameTemplate: nameTemplate.isEmpty ? Self.defaultName : nameTemplate,
            deleteOriginal: deleteOriginal,
            sendImage: sendImageToModel,
            provider: p,
            baseURL: baseURL(for: p),
            model: models[p.id] ?? "",
            apiKey: Keychain.get(p.id)
        )
    }
}

/// Unveränderliche Kopie der Einstellungen für einen Verarbeitungslauf.
struct ProcessingConfig: Sendable {
    let doneFolder: URL
    let failedFolder: URL
    let compression: CompressionLevel
    let compressionParams: (dpi: Double, quality: Double)?
    let nameTemplate: String
    let deleteOriginal: Bool
    let sendImage: Bool
    let provider: AIProvider
    let baseURL: String
    let model: String
    let apiKey: String?
}
