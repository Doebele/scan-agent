import Foundation

/// Ein Namensvorschlag der KI, aufgeteilt in Bausteine für das Namensschema.
struct NameSuggestion: Codable, Hashable, Sendable {
    var datum: String
    var absender: String
    var art: String
    var thema: String

    func fileName(template: String) -> String {
        var name = template
        for (key, value) in [("datum", datum), ("absender", absender), ("art", art), ("thema", thema)] {
            name = name.replacingOccurrences(of: "{\(key)}", with: FileNamer.clean(value))
        }
        return FileNamer.tidy(name)
    }
}

enum NameSuggester {
    static let system = """
    Du benennst gescannte Dokumente für ein privates Archiv (Paperless). \
    Lies den Inhalt und antworte NUR mit JSON in genau dieser Form:
    {"vorschlaege":[{"datum":"YYYY-MM-DD","absender":"…","art":"…","thema":"…"}]}
    Regeln:
    - Bis zu 3 Vorschläge, der beste zuerst.
    - datum: das Datum des Dokuments (Briefdatum, Rechnungsdatum), nicht das Scan-Datum. Unbekannt = "".
    - absender: Firma, Behörde oder Person, kurz (z. B. "UBS Switzerland AG", "Stadtwerke Kreuzlingen").
    - art: Dokumentart in einem Wort (z. B. Rechnung, Vertrag, Kündigung, Bestätigung, Zeugnis, Bescheid).
    - thema: 1–4 Wörter zum Inhalt (z. B. "Strom Oktober", "Hundesteuer 2026").
    - Sprache des Dokuments verwenden, keine Sonderzeichen wie / : * ?
    """

    /// `avoid`: aktueller Dateiname, wenn bewusst andere Vorschläge gewünscht sind.
    static func suggest(text: String, imageJPEG: Data?, client: AIClient, avoid: String? = nil) async throws -> [NameSuggestion] {
        // Das Apple-Modell hat ein kleines Kontextfenster (ca. 4000 Tokens).
        let limit = client.provider.kind == .apple ? 2500 : 8000
        let excerpt = String(text.prefix(limit))
        var user = excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Der Text konnte nicht erkannt werden. Nutze das Bild."
            : "Inhalt des Dokuments:\n\n\(excerpt)"
        if let avoid {
            user += "\n\nDer aktuelle Dateiname ist „\(avoid)“. Mache 3 andere, möglichst treffendere Vorschläge."
        }
        let image = client.provider.kind == .apple ? nil : imageJPEG
        let answer = try await client.complete(system: system, user: user, imageJPEG: image)
        return parse(answer)
    }

    /// Holt das JSON auch dann heraus, wenn das Modell Text oder ```-Blöcke drumherum schreibt.
    static func parse(_ answer: String) -> [NameSuggestion] {
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}") else { return [] }
        let json = String(answer[start...end])
        struct Wrapper: Decodable { let vorschlaege: [Loose] }
        struct Loose: Decodable {
            let datum: String?; let absender: String?; let art: String?; let thema: String?
        }
        guard let data = json.data(using: .utf8),
              let wrapper = try? JSONDecoder().decode(Wrapper.self, from: data) else { return [] }
        let list = wrapper.vorschlaege.map {
            NameSuggestion(datum: normalizeDate($0.datum ?? ""), absender: $0.absender ?? "",
                           art: $0.art ?? "", thema: $0.thema ?? "")
        }
        .filter { !($0.absender + $0.art + $0.thema).trimmingCharacters(in: .whitespaces).isEmpty }
        return Array(list.prefix(3))
    }

    /// Akzeptiert auch 24.09.2026 und macht daraus 2026-09-24.
    static func normalizeDate(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil { return t }
        let parts = t.split(whereSeparator: { $0 == "." || $0 == "/" }).map(String.init)
        if parts.count == 3, parts[2].count == 4, let d = Int(parts[0]), let m = Int(parts[1]) {
            return String(format: "%@-%02d-%02d", parts[2], m, d)
        }
        return t
    }
}

enum FileNamer {
    /// Ein Baustein: unerlaubte Zeichen raus, Leerzeichen zu Unterstrich (wie im Done-Ordner üblich).
    static func clean(_ s: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let cleaned = s.components(separatedBy: forbidden).joined(separator: " ")
        return cleaned.split(whereSeparator: { $0.isWhitespace }).joined(separator: "_")
    }

    /// Doppelte/äußere Trennzeichen entfernen, Länge begrenzen.
    static func tidy(_ s: String) -> String {
        var name = s
        while name.contains("__") { name = name.replacingOccurrences(of: "__", with: "_") }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: "_- ."))
        if name.count > 150 { name = String(name.prefix(150)) }
        return name
    }

    /// Ersatzname, falls die KI nichts Brauchbares liefert. Nie ein leerer Name.
    static func fallback(original: URL) -> String {
        let base = tidy(clean(original.deletingPathExtension().lastPathComponent))
        let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        return base.isEmpty ? "Scan_\(stamp)" : base
    }

    /// Hängt _2, _3 … an, falls der Name im Ordner schon existiert.
    static func uniqueURL(in folder: URL, name: String, ext: String = "pdf") -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent(name).appendingPathExtension(ext)
        var n = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(name)_\(n)").appendingPathExtension(ext)
            n += 1
        }
        return candidate
    }
}
