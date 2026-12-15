import Foundation
import PDFKit

/// Ein verarbeitetes Dokument (für den Verlauf im Menü).
struct HistoryEntry: Codable, Identifiable, Sendable {
    var id = UUID()
    var date = Date()
    var originalName: String
    var finalName: String?
    var suggestions: [String] = []
    var sizeBefore: Int64 = 0
    var sizeAfter: Int64 = 0
    var compression: String = ""
    var model: String = ""
    var error: String?

    var succeeded: Bool { error == nil && finalName != nil }
}

/// Fehler, bei denen die Datei im Eingang bleibt und später erneut versucht wird.
struct RetryLaterError: LocalizedError {
    let underlying: Error
    var errorDescription: String? { L("KI nicht erreichbar, neuer Versuch später: %@", underlying.localizedDescription) }
}

/// Die eigentliche Verarbeitung eines Dokuments: PDF → OCR → Namen → Komprimieren → Ablegen.
enum Processor {
    static func process(_ url: URL, config: ProcessingConfig) async throws -> HistoryEntry {
        let fm = FileManager.default
        var entry = HistoryEntry(originalName: url.lastPathComponent)
        entry.sizeBefore = fileSize(url)
        entry.model = config.model.isEmpty ? config.provider.label : "\(config.provider.label): \(config.model)"

        // 1. PDF
        let doc = try PDFTools.load(url)

        // 2. OCR (läuft lokal mit Apple Vision)
        let ocr = try OCR.recognize(doc)

        // 3. Namensvorschläge
        let client = AIClient(provider: config.provider, baseURL: config.baseURL,
                              apiKey: config.apiKey, model: config.model)
        let image = (config.sendImage || ocr.fullText.count < 20) ? PDFTools.previewJPEG(doc) : nil
        let suggestions: [NameSuggestion]
        do {
            suggestions = try await NameSuggester.suggest(text: ocr.fullText, imageJPEG: image, client: client)
        } catch {
            throw RetryLaterError(underlying: error)
        }
        entry.suggestions = suggestions.map { $0.fileName(template: config.nameTemplate) }.filter { !$0.isEmpty }

        // 4. Umbenennen: bester Vorschlag, sonst Ersatzname
        let name = entry.suggestions.first ?? FileNamer.fallback(original: url)
        try fm.createDirectory(at: config.doneFolder, withIntermediateDirectories: true)
        let target = FileNamer.uniqueURL(in: config.doneFolder, name: name)

        // 5. Komprimieren (nur bei Scans; digitale PDFs bleiben unverändert)
        let isPDF = url.pathExtension.lowercased() == "pdf"
        if let params = config.compressionParams, !ocr.hadTextLayer {
            let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
            defer { try? fm.removeItem(at: temp) }
            try PDFTools.writeCompressed(doc, ocr: ocr, dpi: params.dpi, quality: params.quality, to: temp)
            if isPDF, fileSize(temp) >= entry.sizeBefore {
                try fm.copyItem(at: url, to: target)
                entry.compression = L("%@ (Original war kleiner)", config.compression.label)
            } else {
                try fm.copyItem(at: temp, to: target)
                entry.compression = L("%@ · %ld dpi · Qualität %ld %%", config.compression.label, Int(params.dpi), Int(params.quality * 100))
            }
        } else if isPDF {
            try fm.copyItem(at: url, to: target)
            entry.compression = ocr.hadTextLayer ? L("Keine (digitales PDF)") : L("Aus")
        } else {
            guard doc.write(to: target) else { throw PDFToolsError.writeFailed }
            entry.compression = L("Aus")
        }
        entry.sizeAfter = fileSize(target)
        entry.finalName = target.lastPathComponent

        // 6. Original entfernen (in den Papierkorb, damit nichts endgültig verloren geht)
        if config.deleteOriginal {
            try? fm.trashItem(at: url, resultingItemURL: nil)
        }
        return entry
    }

    /// Verschiebt eine Datei, die nicht verarbeitet werden konnte, in den Fehler-Ordner.
    static func moveToFailed(_ url: URL, config: ProcessingConfig) {
        let fm = FileManager.default
        try? fm.createDirectory(at: config.failedFolder, withIntermediateDirectories: true)
        var name = FileNamer.tidy(url.deletingPathExtension().lastPathComponent)
        if name.isEmpty { name = FileNamer.fallback(original: url) }
        let target = FileNamer.uniqueURL(in: config.failedFolder, name: name, ext: url.pathExtension.lowercased())
        try? fm.moveItem(at: url, to: target)
    }

    static func fileSize(_ url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    }
}
