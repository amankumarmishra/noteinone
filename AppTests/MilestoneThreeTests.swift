import NoteinoneCore
import PDFKit
import PencilKit
import Testing
import UIKit
@testable import Noteinone

/// Markup, page editing, export and text recognition, run on the simulator against real PDFKit, PencilKit and Vision.
@MainActor
struct MilestoneThreeTests {
    let db: AppDatabase
    let files: DocumentFiles
    let sandbox = FileManager.default.temporaryDirectory.appending(path: "m3-\(UUID().uuidString)")

    init() throws {
        db = try AppDatabase.inMemory()
        files = DocumentFiles(root: sandbox)
    }

    @Test func movedPagesOpenInTheirNewOrderWithTheSourceUntouched() throws {
        let pdf = try importPDF(pages: ["One", "Two", "Three"])
        let original = try Data(contentsOf: files.pdfURL(for: pdf.id))
        try db.editPages(pdf.id, .move(from: 2, destination: 0), files: files)
        try db.editPages(pdf.id, .insert(.template(.grid), index: 1), files: files)

        let loaded = try ReaderDocument.load(#require(try db.document(pdf.id)), files: files)
        let texts = (0..<loaded.pageCount).map { loaded.page(at: $0)?.string ?? "" }
        #expect(texts.count == 4)
        #expect(texts[0].contains("Three") && texts[2].contains("One") && texts[3].contains("Two"))
        #expect(texts[1].isEmpty, "The inserted page is a blank grid page")
        #expect(try Data(contentsOf: files.pdfURL(for: pdf.id)) == original)
    }

    @Test func savedMarkupIsAttachedToItsPage() throws {
        let pdf = try importPDF(pages: ["Marked", "Plain"])
        let line = CGRect(x: 72, y: 700, width: 120, height: 20)
        try files.saveAnnotations(
            [PageAnnotation(kind: .highlight, colour: .yellow, bounds: line, lines: [line]),
             PageAnnotation(kind: .note, colour: .blue, bounds: CGRect(x: 300, y: 300, width: 24, height: 24), text: "Check")],
            for: pdf.id, page: 0
        )
        let loaded = try ReaderDocument.load(#require(try db.document(pdf.id)), files: files)
        let types = loaded.page(at: 0)?.annotations.compactMap(\.type) ?? []
        #expect(types.contains { $0.contains("Highlight") } && types.contains { $0.hasSuffix("Text") }, "Got \(types)")
        #expect(loaded.page(at: 1)?.annotations.isEmpty == true)
    }

    @Test func exportFlattensInkAndWatermarkWithoutChangingTheOriginal() throws {
        let pdf = try importPDF(pages: ["Body"])
        let original = try Data(contentsOf: files.pdfURL(for: pdf.id))
        let ink = drawing(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 300, y: 300))
        try files.saveInk(ink.dataRepresentation(), for: pdf.id, page: 0)

        let url = try ExportedPDF(document: #require(try db.document(pdf.id)), files: files, watermark: "DRAFT").render()
        let exported = try #require(PDFDocument(url: url))
        #expect(exported.pageCount == 1)
        let text = exported.page(at: 0)?.string ?? ""
        #expect(text.contains("Body") && text.contains("DRAFT"), "Got \(text)")
        #expect(try Data(contentsOf: files.pdfURL(for: pdf.id)) == original)
    }

    @Test func strokeHeldStillAtTheEndBecomesAStraightLine() throws {
        let wobbly = (0...20).map { CGPoint(x: Double($0) * 10, y: $0.isMultiple(of: 2) ? 0 : 6) }
        let held = Array(repeating: wobbly[wobbly.count - 1], count: 10)
        let points = (wobbly + held).enumerated().map { index, point in
            PKStrokePoint(location: point, timeOffset: Double(index) * 0.06, size: CGSize(width: 3, height: 3),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        let drawing = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: path)])
        let lift = path.creationDate.addingTimeInterval(points[points.count - 1].timeOffset)

        let straight = try #require(drawing.straighteningLastStroke(liftedAt: lift))
        let heights = straight.strokes[0].path.map(\.location.y)
        #expect(heights.allSatisfy { abs($0 - heights[0]) < 0.5 }, "Every point of the line sits on one height")
        // The same wobbly stroke lifted the moment it ends, with no pause.
        let quick = PKStrokePath(controlPoints: Array(points.prefix(wobbly.count)), creationDate: path.creationDate)
        let quickLift = path.creationDate.addingTimeInterval(points[wobbly.count - 1].timeOffset)
        #expect(PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: quick)])
            .straighteningLastStroke(liftedAt: quickLift) == nil, "A stroke lifted without a pause stays freehand")
    }

    @Test func scannedPageTextIsRecognisedAndStored() async throws {
        let id = UUID()
        let source = sandbox.appending(path: "scan.pdf")
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        try scannedPDF(text: "NOTEINONE").write(to: source)
        try files.importPDF(from: source, as: id)
        try db.addPDF(id: id, title: "Scan", pageCount: 1)

        let recognizer = TextRecognizer(database: db, files: files)
        recognizer.enqueue(id)
        var stored: [PageText] = []
        for _ in 0..<120 where stored.isEmpty {
            try await Task.sleep(for: .milliseconds(500))
            stored = try db.pageText(of: id)
        }
        let page = try #require(stored.first)
        #expect(page.source == .ocr)
        #expect(page.text.uppercased().contains("NOTEINONE"), "Got \(page.text)")
    }

    // MARK: - Fixtures

    /// A PDF with a real text layer, one page per string.
    private func importPDF(pages: [String]) throws -> Document {
        let id = UUID()
        let source = sandbox.appending(path: "\(id).pdf")
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).writePDF(to: source) { context in
            for text in pages {
                context.beginPage()
                (text as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 36)])
            }
        }
        try files.importPDF(from: source, as: id)
        return try db.addPDF(id: id, title: "Test", pageCount: pages.count)
    }

    /// A page that is only a picture of text, like a scan: no text layer.
    private func scannedPDF(text: String) -> Data {
        let size = CGSize(width: 612, height: 792)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            (text as NSString).draw(at: CGPoint(x: 72, y: 300), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 64)])
        }
        return UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { context in
            context.beginPage()
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func drawing(from start: CGPoint, to end: CGPoint) -> PKDrawing {
        let points = [start, end].enumerated().map { index, point in
            PKStrokePoint(location: point, timeOffset: Double(index), size: CGSize(width: 4, height: 4),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: path)])
    }
}
