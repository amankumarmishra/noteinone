import CoreTransferable
import NoteinoneCore
import PDFKit
import PencilKit
import SwiftUI
import UniformTypeIdentifiers

/// A flattened copy of a document for the share sheet: each page's content and annotations with its ink on top,
/// plus an optional diagonal watermark. It is rendered only when the user picks where to share it.
struct ExportedPDF: Transferable {
    let document: Document
    let files: DocumentFiles
    let watermark: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { export in
            SentTransferredFile(try export.render())
        }
    }

    enum ExportError: LocalizedError {
        case unreadableInk(page: Int)

        var errorDescription: String? {
            switch self {
            case .unreadableInk(let page): "The ink on page \(page + 1) couldn't be read, so the PDF wasn't exported."
            }
        }
    }

    func render() throws -> URL {
        let pdf = try ReaderDocument.load(document, files: files)
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "Export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(document.title.replacing("/", with: "-")).pdf")
        var failure: ExportError?
        try UIGraphicsPDFRenderer(bounds: .zero).writePDF(to: url) { context in
            for index in 0..<pdf.pageCount {
                guard let page = pdf.page(at: index) else { continue }
                do {
                    let ink = try files.loadInk(for: document.id, page: index).map(PKDrawing.init(data:))
                    draw(page, ink: ink, in: context)
                } catch {
                    failure = .unreadableInk(page: index)
                    return
                }
            }
        }
        if let failure { throw failure }
        return url
    }

    private func draw(_ page: PDFPage, ink: PKDrawing?, in context: UIGraphicsPDFRendererContext) {
        if document.hasWideMargin {
            // The same widening as the reader, so ink written in the margin is kept.
            var crop = page.bounds(for: .cropBox)
            crop.size.width *= 1.5
            page.setBounds(page.bounds(for: .mediaBox).union(crop), for: .mediaBox)
            page.setBounds(crop, for: .cropBox)
        }
        let crop = page.bounds(for: .cropBox).size
        let size = page.rotation.isMultiple(of: 180) ? crop : CGSize(width: crop.height, height: crop.width)
        let bounds = CGRect(origin: .zero, size: size)
        context.beginPage(withBounds: bounds, pageInfo: [:])
        let cgContext = context.cgContext

        cgContext.saveGState()
        // UIKit's top-left origin to PDF space, then the page's own rotation and crop origin.
        cgContext.translateBy(x: 0, y: size.height)
        cgContext.scaleBy(x: 1, y: -1)
        page.transform(cgContext, for: .cropBox)
        page.draw(with: .cropBox, to: cgContext)
        cgContext.restoreGState()

        // Ink is stored in the shown page's coordinates, with a top-left origin.
        let area = ink?.bounds.intersection(bounds) ?? .null
        if let ink, !area.isEmpty {
            var image = UIImage()
            // Light appearance, so dark-mode rendering doesn't invert the ink colours.
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                image = ink.image(from: area, scale: 3)
            }
            image.draw(in: area)
        }
        drawWatermark(in: bounds, context: cgContext)
    }

    private func drawWatermark(in bounds: CGRect, context: CGContext) {
        let text = watermark.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let diagonal = hypot(bounds.width, bounds.height)
        let measured = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 100, weight: .semibold)])
            .size()
        // Large on the page, but never longer than most of the diagonal.
        let fontSize = min(bounds.width / 8, 100 * diagonal * 0.8 / max(measured.width, 1))
        let label = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
            .foregroundColor: UIColor(white: 0.5, alpha: 0.25)
        ])
        let labelSize = label.size()
        context.saveGState()
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: -atan2(bounds.height, bounds.width))
        label.draw(at: CGPoint(x: -labelSize.width / 2, y: -labelSize.height / 2))
        context.restoreGState()
    }
}

/// The reader's export button: an optional watermark, then the system share sheet.
struct ExportButton: View {
    let document: Document
    let files: DocumentFiles
    /// Writes ink still waiting for its save debounce, so the export includes the latest strokes.
    let flushInk: () -> Void
    @State private var isPresented = false
    @State private var watermark = ""

    var body: some View {
        Button("Export PDF", systemImage: "square.and.arrow.up") {
            flushInk()
            isPresented = true
        }
        .popover(isPresented: $isPresented) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Export PDF").font(.headline)
                TextField("Watermark (optional)", text: $watermark)
                    .textFieldStyle(.roundedBorder)
                ShareLink(
                    item: ExportedPDF(document: document, files: files, watermark: watermark),
                    preview: SharePreview(document.title)
                ) {
                    Label("Share PDF", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
            }
            .labelStyle(.titleAndIcon)
            .padding(20)
            .frame(width: 320)
        }
    }
}
