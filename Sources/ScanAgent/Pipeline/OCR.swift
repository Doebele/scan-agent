import Foundation
import PDFKit
import Vision
import CoreGraphics
import ImageIO

/// Eine erkannte Textzeile. `box` ist normiert (0…1), Ursprung unten links – wie bei PDF.
struct OCRLine: Sendable {
    let text: String
    let box: CGRect
}

/// Ergebnis der Texterkennung für ein ganzes Dokument.
struct OCRResult: Sendable {
    /// Zeilen je Seite. Leer, wenn das PDF schon Text enthielt.
    var pages: [[OCRLine]]
    var fullText: String
    /// true = PDF hatte bereits Text (z. B. digital erzeugt), keine OCR nötig.
    var hadTextLayer: Bool
}

enum OCR {
    /// Ab so vielen Zeichen pro Seite gilt ein PDF als „hat schon Text“.
    private static let textThreshold = 40

    static func recognize(_ doc: PDFDocument) throws -> OCRResult {
        let existing = (0..<doc.pageCount).map { doc.page(at: $0)?.string ?? "" }
        let chars = existing.reduce(0) { $0 + $1.trimmingCharacters(in: .whitespacesAndNewlines).count }
        if doc.pageCount > 0, chars >= textThreshold * doc.pageCount {
            return OCRResult(pages: [], fullText: existing.joined(separator: "\n\n"), hadTextLayer: true)
        }

        var pages: [[OCRLine]] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i), let image = PageRenderer.render(page, dpi: 300) else {
                pages.append([]); continue
            }
            pages.append(try recognize(image))
        }
        let text = pages.map { $0.map(\.text).joined(separator: "\n") }.joined(separator: "\n\n")
        return OCRResult(pages: pages, fullText: text, hadTextLayer: false)
    }

    static func recognize(_ image: CGImage) throws -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["de-DE", "en-US", "fr-FR", "it-IT"]
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        return (request.results ?? []).compactMap { obs in
            guard let text = obs.topCandidates(1).first?.string, !text.isEmpty else { return nil }
            return OCRLine(text: text, box: obs.boundingBox)
        }
    }
}

/// Rendert PDF-Seiten als Bild.
enum PageRenderer {
    static func render(_ page: PDFPage, dpi: Double) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let rotation = page.rotation % 180 != 0
        let wPt = rotation ? bounds.height : bounds.width
        let hPt = rotation ? bounds.width : bounds.height
        let scale = dpi / 72.0
        let w = max(1, Int(wPt * scale)), h = max(1, Int(hPt * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: ctx) // berücksichtigt die Seitendrehung
        return ctx.makeImage()
    }

    static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
