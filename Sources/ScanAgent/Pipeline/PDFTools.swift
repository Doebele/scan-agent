import Foundation
import AppKit
import PDFKit
import CoreText
import ImageIO

enum PDFToolsError: LocalizedError {
    case unreadable(String)
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .unreadable(let name): return L("Datei kann nicht gelesen werden: %@", name)
        case .writeFailed: return L("PDF konnte nicht geschrieben werden.")
        }
    }
}

enum PDFTools {
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "tif", "tiff", "heic", "heif", "bmp", "gif"]
    static let supportedExtensions: Set<String> = imageExtensions.union(["pdf"])

    // MARK: Schritt 1: in PDF umwandeln

    /// Öffnet ein PDF oder baut aus einem Bild (auch mehrseitiges TIFF) ein PDF.
    static func load(_ url: URL) throws -> PDFDocument {
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
                throw PDFToolsError.unreadable(url.lastPathComponent)
            }
            return doc
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw PDFToolsError.unreadable(url.lastPathComponent)
        }
        let doc = PDFDocument()
        for i in 0..<CGImageSourceGetCount(source) {
            guard let cg = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            // Scans auf A4-Breite (595 pt) skalieren, Höhe im Verhältnis.
            let width: CGFloat = 595
            let height = width * CGFloat(cg.height) / CGFloat(cg.width)
            let image = NSImage(cgImage: cg, size: NSSize(width: width, height: height))
            if let page = PDFPage(image: image) { doc.insert(page, at: doc.pageCount) }
        }
        guard doc.pageCount > 0 else { throw PDFToolsError.unreadable(url.lastPathComponent) }
        return doc
    }

    // MARK: Schritt 5: komprimieren + unsichtbare Textebene

    /// Schreibt jede Seite als JPEG mit der gewählten Auflösung/Qualität neu und legt den OCR-Text
    /// unsichtbar darüber, damit das PDF durchsuchbar bleibt.
    static func writeCompressed(_ doc: PDFDocument, ocr: OCRResult, dpi: Double, quality: Double, to url: URL) throws {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw PDFToolsError.writeFailed }

        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i), let image = PageRenderer.render(page, dpi: dpi),
                  let jpeg = PageRenderer.jpeg(image, quality: quality),
                  let provider = CGDataProvider(data: jpeg as CFData),
                  let jpegImage = CGImage(jpegDataProviderSource: provider, decode: nil,
                                          shouldInterpolate: true, intent: .defaultIntent)
            else { throw PDFToolsError.writeFailed }

            // Seitengröße in Punkten (bereits gedreht wie angezeigt).
            let size = CGSize(width: CGFloat(image.width) * 72 / dpi, height: CGFloat(image.height) * 72 / dpi)
            var box = CGRect(origin: .zero, size: size)
            ctx.beginPage(mediaBox: &box)
            ctx.draw(jpegImage, in: box)
            if i < ocr.pages.count { drawInvisibleText(ocr.pages[i], in: ctx, pageSize: size) }
            ctx.endPage()
        }
        ctx.closePDF()
        try (data as Data).write(to: url, options: .atomic)
    }

    private static func drawInvisibleText(_ lines: [OCRLine], in ctx: CGContext, pageSize: CGSize) {
        ctx.saveGState()
        ctx.setTextDrawingMode(.invisible)
        for line in lines {
            let rect = CGRect(x: line.box.minX * pageSize.width, y: line.box.minY * pageSize.height,
                              width: line.box.width * pageSize.width, height: line.box.height * pageSize.height)
            guard rect.width > 1, rect.height > 1 else { continue }
            let font = CTFontCreateWithName("Helvetica" as CFString, rect.height * 0.85, nil)
            let attr = NSAttributedString(string: line.text, attributes: [.font: font])
            let ctLine = CTLineCreateWithAttributedString(attr)
            let natural = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
            guard natural > 0 else { continue }
            ctx.textMatrix = CGAffineTransform(scaleX: rect.width / natural, y: 1)
            ctx.textPosition = CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.15)
            CTLineDraw(ctLine, ctx)
        }
        ctx.restoreGState()
    }

    /// Eine Seite als JPEG (für Modelle, die Bilder lesen können).
    static func previewJPEG(_ doc: PDFDocument, page index: Int = 0) -> Data? {
        guard let page = doc.page(at: index), let image = PageRenderer.render(page, dpi: 110) else { return nil }
        return PageRenderer.jpeg(image, quality: 0.7)
    }
}
