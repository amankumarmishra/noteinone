import Foundation
import GRDB
import Testing
@testable import NoteinoneCore

struct PageTextTests {
    let db: AppDatabase

    init() throws {
        db = try AppDatabase.inMemory()
    }

    private func text(_ id: UUID, _ page: Int, _ text: String, _ source: PageTextSource = .ocr) -> PageText {
        PageText(documentID: id, pageIndex: page, text: text, source: source, recognisedAt: Date(timeIntervalSince1970: 1))
    }

    @Test func migrationCreatesPageTextTable() throws {
        let columns = try db.reader.read { try $0.columns(in: "pageText").map(\.name) }
        #expect(columns == ["documentID", "pageIndex", "text", "source", "recognisedAt"])
    }

    @Test func savesReadsAndClearsTextInPageOrder() throws {
        let pdf = try db.addPDF(id: UUID(), title: "Scan", pageCount: 3)
        let other = try db.addPDF(id: UUID(), title: "Other", pageCount: 1)
        try db.savePageText([text(pdf.id, 2, "third"), text(pdf.id, 0, "first", .pdf), text(other.id, 0, "else")])

        let saved = try db.pageText(of: pdf.id)
        #expect(saved.map(\.text) == ["first", "third"])
        #expect(saved.map(\.source) == [.pdf, .ocr])
        #expect(saved.first?.recognisedAt == Date(timeIntervalSince1970: 1))

        try db.clearPageText(of: pdf.id)
        #expect(try db.pageText(of: pdf.id).isEmpty)
        #expect(try db.pageText(of: other.id).map(\.text) == ["else"])
    }

    @Test func savingAPageAgainReplacesItsText() throws {
        let pdf = try db.addPDF(id: UUID(), title: "Scan", pageCount: 1)
        try db.savePageText([text(pdf.id, 0, "draft")])
        try db.savePageText([text(pdf.id, 0, "final")])
        #expect(try db.pageText(of: pdf.id).map(\.text) == ["final"])
    }

    @Test func listsPagesAndDocumentsStillNeedingText() throws {
        let scan = try db.addPDF(id: UUID(), title: "Scan", pageCount: 4, now: Date(timeIntervalSince1970: 1))
        let done = try db.addPDF(id: UUID(), title: "Done", pageCount: 1, now: Date(timeIntervalSince1970: 2))
        let fresh = try db.addPDF(id: UUID(), title: "Fresh", pageCount: 2, now: Date(timeIntervalSince1970: 3))
        let notebook = try db.createNotebook(title: "Notes", cover: .blue, template: .ruled)
        try db.savePageText([text(scan.id, 0, "a", .pdf), text(scan.id, 2, ""), text(done.id, 0, "b", .pdf)])

        #expect(try db.pagesNeedingText(of: scan.id) == [1, 3])
        #expect(try db.pagesNeedingText(of: done.id).isEmpty)
        #expect(try db.pagesNeedingText(of: notebook.id).isEmpty)
        #expect(try db.pagesNeedingText(of: UUID()).isEmpty)
        #expect(try db.documentsNeedingText() == [scan.id, fresh.id])
    }

    @Test func textIsKeyedBySourcePageWhenPagesAreEdited() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-text-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let files = DocumentFiles(root: sandbox)
        let pdf = try db.addPDF(id: UUID(), title: "Slides", pageCount: 3)
        try db.savePageText([text(pdf.id, 0, "a")])

        // An inserted blank page needs no text, and moving pages doesn't change which source pages are left.
        try db.editPages(pdf.id, .insert(.template(.grid), index: 1), files: files)
        try db.editPages(pdf.id, .move(from: 3, destination: 0), files: files)
        #expect(try db.pagesNeedingText(of: pdf.id) == [1, 2])

        try db.savePageText([text(pdf.id, 1, "b"), text(pdf.id, 2, "c")])
        #expect(try db.documentsNeedingText().isEmpty)
    }

    @Test func recognitionResumesWithTheRemainingPagesAfterRestart() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "noteinone-\(UUID().uuidString)/library.sqlite")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let first = try AppDatabase.open(at: url)
        let scan = try first.addPDF(id: UUID(), title: "Scan", pageCount: 3)
        try first.savePageText([text(scan.id, 0, "page one")])

        let reopened = try AppDatabase.open(at: url)
        #expect(try reopened.documentsNeedingText() == [scan.id])
        #expect(try reopened.pagesNeedingText(of: scan.id) == [1, 2])
        #expect(try reopened.pageText(of: scan.id).map(\.text) == ["page one"])
    }

    @Test func deletingADocumentDeletesItsText() throws {
        let pdf = try db.addPDF(id: UUID(), title: "Scan", pageCount: 2)
        try db.savePageText([text(pdf.id, 0, "a"), text(pdf.id, 1, "b")])
        try db.deleteDocument(pdf.id)
        #expect(try db.reader.read { try PageText.fetchCount($0) } == 0)
    }

    @Test func textForAMissingDocumentIsRejected() throws {
        #expect(throws: DatabaseError.self) { try db.savePageText([text(UUID(), 0, "orphan")]) }
    }
}
