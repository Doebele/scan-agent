import Foundation
import AppKit

enum AIError: LocalizedError {
    case noModel
    case missingKey(String)
    case http(Int, String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .noModel: return L("Kein KI-Modell gewählt.")
        case .missingKey(let p): return L("Für %@ fehlt der API-Key.", p)
        case .http(let code, let body): return L("KI-Anfrage fehlgeschlagen (%ld): %@", code, String(body.prefix(200)))
        case .badResponse: return L("Unerwartete Antwort vom KI-Modell.")
        }
    }
}

/// Spricht mit dem gewählten KI-Anbieter.
struct AIClient: Sendable {
    let provider: AIProvider
    let baseURL: String
    let apiKey: String?
    var model: String = ""

    private var session: URLSession {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 180
        return URLSession(configuration: cfg)
    }

    // MARK: Modellliste

    /// Lädt die installierten (lokal) bzw. verfügbaren (Cloud) Modelle.
    func listModels() async throws -> [String] {
        if provider.kind == .apple {
            // Es gibt genau ein Modell. Ob es gerade bereit ist, zeigt die Einstellungsseite separat an.
            return [AppleModel.modelName]
        }
        if provider.needsKey, apiKey == nil { throw AIError.missingKey(provider.label) }
        var req = URLRequest(url: URL(string: "\(baseURL)/models")!)
        addHeaders(&req)
        let (data, resp) = try await session.data(for: req)
        try check(resp, data)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["data"] as? [[String: Any]] else { throw AIError.badResponse }
        let ids = items.compactMap { $0["id"] as? String }
            .map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 } // Gemini
        return ids.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    // MARK: Chat

    /// Schickt eine Anfrage und liefert den Antworttext. `imageJPEG` ist optional (erste Seite des Scans).
    func complete(system: String, user: String, imageJPEG: Data? = nil) async throws -> String {
        guard !model.isEmpty else { throw AIError.noModel }
        if provider.needsKey, apiKey == nil { throw AIError.missingKey(provider.label) }
        switch provider.kind {
        case .openAICompatible: return try await completeOpenAI(system: system, user: user, image: imageJPEG)
        case .anthropic: return try await completeAnthropic(system: system, user: user, image: imageJPEG)
        case .apple: return try await AppleModel.complete(system: system, user: user) // nur Text
        }
    }

    private func completeOpenAI(system: String, user: String, image: Data?) async throws -> String {
        var content: [[String: Any]] = [["type": "text", "text": user]]
        if let image {
            content.append(["type": "image_url",
                            "image_url": ["url": "data:image/jpeg;base64,\(image.base64EncodedString())"]])
        }
        let body: [String: Any] = [
            "model": model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": content],
            ],
        ]
        var req = URLRequest(url: URL(string: "\(baseURL)/chat/completions")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        addHeaders(&req)
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        try check(resp, data)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String else { throw AIError.badResponse }
        return text
    }

    private func completeAnthropic(system: String, user: String, image: Data?) async throws -> String {
        var content: [[String: Any]] = []
        if let image {
            content.append(["type": "image",
                            "source": ["type": "base64", "media_type": "image/jpeg",
                                       "data": image.base64EncodedString()]])
        }
        content.append(["type": "text", "text": user])
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": system,
            "messages": [["role": "user", "content": content]],
        ]
        var req = URLRequest(url: URL(string: "\(baseURL)/messages")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        addHeaders(&req)
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        try check(resp, data)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = json["content"] as? [[String: Any]] else { throw AIError.badResponse }
        return blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined()
    }

    // MARK: Bildtest

    /// Prüft, ob das Modell Bilder lesen kann: Es bekommt ein Bild mit einer Zahl und muss sie nennen.
    func testVision() async throws -> Bool {
        if provider.kind == .apple { return false } // Apple-Modell kann keine Bilder lesen
        let number = String(Int.random(in: 1000...9999))
        guard let jpeg = Self.renderTestImage(number) else { return false }
        let answer = try await complete(
            system: "Antworte nur mit der Zahl, die im Bild steht.",
            user: "Welche Zahl steht im Bild?",
            imageJPEG: jpeg)
        return answer.contains(number)
    }

    private static func renderTestImage(_ text: String) -> Data? {
        let size = NSSize(width: 400, height: 160)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 90), .foregroundColor: NSColor.black,
        ]
        (text as NSString).draw(at: NSPoint(x: 70, y: 25), withAttributes: attrs)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
    }

    // MARK: Hilfen

    private func addHeaders(_ req: inout URLRequest) {
        guard let apiKey else { return }
        switch provider.kind {
        case .openAICompatible:
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        case .anthropic:
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .apple:
            break
        }
    }

    private func check(_ resp: URLResponse, _ data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { throw AIError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw AIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }
}
