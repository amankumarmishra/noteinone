import NoteinoneCore
import PDFKit
import UIKit

/// Builds the `PDFDocument` the reader shows. Notebooks become in-memory PDFs of template pages,
/// so PDFs and notebooks share one page view, one ink layer and one set of tools.
enum ReaderDocument {
    /// US Letter, in points.
    static let notebookPageSize = CGSize(width: 612, height: 792)

    enum LoadError: LocalizedError {
        case unreadable, locked, unreadableMarkup(page: Int)

        var errorDescription: String? {
            switch self {
            case .unreadable: "This PDF can't be opened. The file may be damaged."
            case .locked: "This PDF is password-protected. Opening protected PDFs isn't supported yet."
            case .unreadableMarkup(let page): "The markup on page \(page) can't be read. The file may be damaged."
            }
        }
    }

    /// The document's pages with the user's markup attached, so everything built on them shows it.
    static func load(_ document: Document, files: DocumentFiles) throws -> PDFDocument {
        let pdf: PDFDocument
        switch document.kind {
        case .pdf:
            guard let source = PDFDocument(url: files.pdfURL(for: document.id)) else { throw LoadError.unreadable }
            guard !source.isLocked else { throw LoadError.locked }
            pdf = source
        case .notebook:
            pdf = PDFDocument()
        }
        arrange(pdf, as: document.pages)
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else { continue }
            let markup: [PageAnnotation]
            do {
                markup = try files.loadAnnotations(for: document.id, page: index)
            } catch {
                throw LoadError.unreadableMarkup(page: index + 1)
            }
            for annotation in markup.flatMap(\.pdfAnnotations) {
                page.addAnnotation(annotation)
            }
        }
        return pdf
    }

    static func templatePage(_ template: PageTemplate) -> PDFPage {
        TemplatePDFPage(template: template)
    }

    /// Puts the pages in display order, in memory only: the stored PDF is never rewritten.
    private static func arrange(_ pdf: PDFDocument, as pages: [PageSlot]) {
        // An untouched PDF keeps PDFKit's lazily loaded pages.
        guard pages != (0..<pdf.pageCount).map(PageSlot.source) else { return }
        let source = (0..<pdf.pageCount).compactMap(pdf.page(at:))
        for index in source.indices.reversed() {
            pdf.removePage(at: index)
        }
        for slot in pages {
            let page = switch slot {
            case .source(let index) where source.indices.contains(index): source[index]
            // A missing source page becomes blank, so later pages keep their numbers and their ink.
            case .source: templatePage(.blank)
            case .template(let template): templatePage(template)
            }
            pdf.insert(page, at: pdf.pageCount)
        }
    }
}

private final class TemplatePDFPage: PDFPage {
    private let template: PageTemplate

    init(template: PageTemplate) {
        self.template = template
        super.init()
        setBounds(CGRect(origin: .zero, size: ReaderDocument.notebookPageSize), for: .mediaBox)
    }

    override func draw(with box: PDFDisplayBox, to context: CGContext) {
        let bounds = bounds(for: box)
        context.saveGState()
        context.setFillColor(UIColor.white.cgColor)
        context.fill(bounds)
        // PDF space has a bottom-left origin; the template draws top-down. The wide margin stays unruled.
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        template.drawLines(in: context, size: CGSize(width: ReaderDocument.notebookPageSize.width, height: bounds.height))
        context.restoreGState()
        // This override replaces PDFKit's own page drawing, which is what normally draws the annotations.
        for annotation in annotations {
            annotation.draw(with: box, in: context)
        }
    }
}
