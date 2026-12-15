import Foundation

/// Ein KI-Anbieter. Fast alle sprechen das OpenAI-Protokoll, nur Anthropic hat ein eigenes.
/// Aufbau wie in Application-Pal: eine Tabelle steuert Aufruf, Modellliste und Einstellungen.
struct AIProvider: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case openAICompatible, anthropic, apple }

    let id: String
    let label: String
    let kind: Kind
    /// Enthält bereits den Versionspfad: Chat = `\(baseURL)/chat/completions`, Modelle = `\(baseURL)/models`.
    let baseURL: String
    let isLocal: Bool
    /// Seite, auf der man den API-Key erzeugt.
    let keyURL: String?
    let keyPlaceholder: String

    var needsKey: Bool { !isLocal }

    static let all: [AIProvider] = [
        .init(id: "apple", label: L("Apple Intelligence (lokal)"), kind: .apple,
              baseURL: "", isLocal: true, keyURL: nil, keyPlaceholder: ""),
        .init(id: "ollama", label: L("Ollama (lokal)"), kind: .openAICompatible,
              baseURL: "http://localhost:11434/v1", isLocal: true, keyURL: nil, keyPlaceholder: ""),
        .init(id: "lmstudio", label: L("LM Studio (lokal)"), kind: .openAICompatible,
              baseURL: "http://localhost:1234/v1", isLocal: true, keyURL: nil, keyPlaceholder: ""),
        .init(id: "anthropic", label: "Anthropic (Claude)", kind: .anthropic,
              baseURL: "https://api.anthropic.com/v1", isLocal: false,
              keyURL: "https://console.anthropic.com/settings/keys", keyPlaceholder: "sk-ant-…"),
        .init(id: "openai", label: "OpenAI", kind: .openAICompatible,
              baseURL: "https://api.openai.com/v1", isLocal: false,
              keyURL: "https://platform.openai.com/api-keys", keyPlaceholder: "sk-…"),
        .init(id: "gemini", label: "Google Gemini", kind: .openAICompatible,
              baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", isLocal: false,
              keyURL: "https://aistudio.google.com/apikey", keyPlaceholder: "AIza…"),
        .init(id: "openrouter", label: "OpenRouter", kind: .openAICompatible,
              baseURL: "https://openrouter.ai/api/v1", isLocal: false,
              keyURL: "https://openrouter.ai/keys", keyPlaceholder: "sk-or-…"),
        .init(id: "mistral", label: "Mistral", kind: .openAICompatible,
              baseURL: "https://api.mistral.ai/v1", isLocal: false,
              keyURL: "https://console.mistral.ai/api-keys", keyPlaceholder: "…"),
        .init(id: "deepseek", label: "DeepSeek", kind: .openAICompatible,
              baseURL: "https://api.deepseek.com/v1", isLocal: false,
              keyURL: "https://platform.deepseek.com/api_keys", keyPlaceholder: "sk-…"),
        .init(id: "xai", label: "Grok (xAI)", kind: .openAICompatible,
              baseURL: "https://api.x.ai/v1", isLocal: false,
              keyURL: "https://console.x.ai", keyPlaceholder: "xai-…"),
    ]

    static func find(_ id: String) -> AIProvider {
        all.first { $0.id == id } ?? all[0]
    }
}
