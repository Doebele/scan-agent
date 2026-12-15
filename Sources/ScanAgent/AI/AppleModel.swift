import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence: das On-Device-Modell von macOS 26 (Foundation Models Framework).
/// Läuft komplett lokal, kostet nichts, versteht aber nur Text (keine Bilder) und hat ein kleines Kontextfenster.
enum AppleModel {
    static let modelName = "Apple On-Device-Modell"

    enum Failure: LocalizedError {
        case unavailable(String)
        var errorDescription: String? {
            if case .unavailable(let why) = self { return L("Apple Intelligence nicht verfügbar: %@", why) }
            return nil
        }
    }

    /// nil = verfügbar, sonst der Grund auf Deutsch.
    static func unavailableReason() -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return nil
            case .unavailable(.deviceNotEligible):
                return L("Dieser Mac unterstützt Apple Intelligence nicht.")
            case .unavailable(.appleIntelligenceNotEnabled):
                return L("Apple Intelligence ist in den Systemeinstellungen ausgeschaltet.")
            case .unavailable(.modelNotReady):
                return L("Das Modell wird noch geladen. Bitte später erneut versuchen.")
            case .unavailable:
                return L("Unbekannter Grund.")
            }
        }
        return L("Benötigt macOS 26 oder neuer.")
        #else
        return L("Diese App wurde ohne Apple-Intelligence-Unterstützung gebaut (Xcode 26 nötig).")
        #endif
    }

    static func complete(system: String, user: String) async throws -> String {
        if let reason = unavailableReason() { throw Failure.unavailable(reason) }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let session = LanguageModelSession(instructions: system)
            let response = try await session.respond(to: user)
            return response.content
        }
        #endif
        throw Failure.unavailable(L("Benötigt macOS 26 oder neuer."))
    }
}
