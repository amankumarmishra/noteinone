import NoteinoneCore
import Observation
import os
import PDFKit
import SwiftUI
import Vision

/// Fills the page text table for search, one PDF at a time in the background: the text layer where a page has one,
/// on-device text recognition where it is a scan. Each page is saved as soon as it is done, so after the app quits
/// the work continues with the pages that are left.
@MainActor @Observable
final class TextRecognizer {
    struct Progress: Equatable {
        let documentID: UUID
        let page: Int
        let total: Int
    }

    /// The scanned page being recognised, counted among the document's pages that need recognition.
    private(set) var progress: Progress?

    private let extractor: PageTextExtractor
    @ObservationIgnored private var queue: [UUID] = []
    @ObservationIgnored private var current: UUID?
    @ObservationIgnored private var isDraining = false

    init(database: AppDatabase, files: DocumentFiles) {
        extractor = PageTextExtractor(database: database, files: files)
    }

    /// Queues every PDF that still has pages without text, such as one interrupted when the app quit.
    func resumeUnfinished() {
        do {
            try extractor.database.documentsNeedingText().forEach(enqueue)
        } catch {
            Self.logger.error("Can't list documents needing text: \(error.localizedDescription)")
        }
    }

    /// Queues a document. Documents that are already complete finish immediately.
    func enqueue(_ id: UUID) {
        guard current != id, !queue.contains(id) else { return }
        queue.append(id)
        guard !isDraining else { return }
        isDraining = true
        Task { await drain() }
    }

    private func drain() async {
        while !queue.isEmpty {
            let id = queue.removeFirst()
            current = id
            let extractor = extractor
            let report: @Sendable (Int, Int) async -> Void = { [weak self] page, total in
                await self?.show(Progress(documentID: id, page: page, total: total))
            }
            do {
                try await Task.detached(priority: .utility) { try await extractor.fillText(of: id, report: report) }.value
            } catch {
                // The unfinished pages are retried the next time the app starts or the document opens.
                Self.logger.error("Text recognition stopped: \(error.localizedDescription)")
            }
            progress = nil
            current = nil
        }
        isDraining = false
    }

    private func show(_ progress: Progress) {
        self.progress = progress
    }

    private static let logger = Logger(subsystem: "io.github.amankumarmishra.noteinone", category: "TextRecognizer")
}

private struct PageTextExtractor: Sendable {
    /// The longest side of a page image, in points. Large enough for small print, small enough to keep one image cheap.
    static let renderBounds = CGSize(width: 1600, height: 1600)

    enum ExtractError: LocalizedError {
        case unreadable

        var errorDescription: String? { "The PDF can't be opened or is password-protected." }
    }

    let database: AppDatabase
    let files: DocumentFiles

    func fillText(of id: UUID, report: @Sendable (Int, Int) async -> Void) async throws {
        let missing = try database.pagesNeedingText(of: id)
        guard !missing.isEmpty else { return }
        let url = files.pdfURL(for: id)
        let scans = try saveTextLayer(of: url, pages: missing, for: id)
        for (done, page) in scans.enumerated() {
            await report(done + 1, scans.count)
            let text = try await recognise(page: page, in: url)
            try database.savePageText([PageText(documentID: id, pageIndex: page, text: text, source: .ocr)])
        }
    }

    /// Saves the text of pages that have a text layer and returns the pages that need recognition.
    private func saveTextLayer(of url: URL, pages: [Int], for id: UUID) throws -> [Int] {
        guard let pdf = PDFDocument(url: url), !pdf.isLocked else { throw ExtractError.unreadable }
        var texts: [PageText] = []
        var scans: [Int] = []
        for index in pages {
            let string = autoreleasepool { index < pdf.pageCount ? pdf.page(at: index)?.string ?? "" : "" }
            if string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                scans.append(index)
            } else {
                texts.append(PageText(documentID: id, pageIndex: index, text: string, source: .pdf))
            }
        }
        try database.savePageText(texts)
        return scans
    }

    private func recognise(page index: Int, in url: URL) async throws -> String {
        // A blank, zero-sized or missing page has nothing to read; saving empty text still marks it done.
        guard let image = autoreleasepool(invoking: { Self.render(page: index, of: url) }) else { return "" }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let lines = try await request.perform(on: image)
        return lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    /// Opens the PDF afresh for each page so PDFKit can release the decoded scan; memory stays flat on long documents.
    private static func render(page index: Int, of url: URL) -> CGImage? {
        guard let pdf = PDFDocument(url: url), index < pdf.pageCount, let page = pdf.page(at: index) else { return nil }
        let size = PageGeometry.fittedSize(of: page.bounds(for: .cropBox).size, rotation: page.rotation, in: renderBounds)
        guard size != .zero else { return nil }
        return page.thumbnail(of: size, for: .cropBox).cgImage
    }
}

/// "Recognising text… 12 of 40" while a document's scanned pages are read; nothing otherwise.
struct RecognitionStatus: View {
    @Environment(LibraryModel.self) private var library
    let documentID: UUID

    var body: some View {
        if let progress = library.textRecognizer.progress, progress.documentID == documentID {
            Text("Recognising text… \(progress.page) of \(progress.total)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
