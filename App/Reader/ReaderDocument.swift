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
            for index in 0..<document.pageCount {
                pdf.insert(notebookPage(document), at: index)
            }
        }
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

    static func notebookPage(_ document: Document) -> PDFPage {
        TemplatePDFPage(template: document.template ?? .blank)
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
    }
}
