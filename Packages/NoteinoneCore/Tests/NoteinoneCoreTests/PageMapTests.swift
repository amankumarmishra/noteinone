import Foundation
import GRDB
import Testing
@testable import NoteinoneCore

struct PageMapTests {
    @Test func editsInsertMoveAndDelete() throws {
        let pages: [PageSlot] = [.source(0), .source(1), .source(2)]

        let inserted = try PageEdit.insert(.template(.grid), index: 1).apply(to: pages)
        #expect(inserted == [.source(0), .template(.grid), .source(1), .source(2)])
        #expect(try PageEdit.insert(.template(.dot), index: 3).apply(to: pages) == pages + [.template(.dot)])
        #expect(try PageEdit.move(from: 0, destination: 2).apply(to: pages) == [.source(1), .source(2), .source(0)])
        #expect(try PageEdit.move(from: 2, destination: 0).apply(to: pages) == [.source(2), .source(0), .source(1)])
        #expect(try PageEdit.delete(index: 1).apply(to: pages) == [.source(0), .source(2)])
    }

    @Test func invalidEditsAreRejected() {
        let pages: [PageSlot] = [.source(0), .source(1)]
        #expect(throws: PageEditError.pageOutOfRange(3)) { try PageEdit.insert(.template(.blank), index: 3).apply(to: pages) }
        #expect(throws: PageEditError.pageOutOfRange(2)) { try PageEdit.move(from: 0, destination: 2).apply(to: pages) }
        #expect(throws: PageEditError.pageOutOfRange(-1)) { try PageEdit.delete(index: -1).apply(to: pages) }
        #expect(throws: PageEditError.lastPage) { try PageEdit.delete(index: 0).apply(to: [.source(0)]) }
    }

    /// `newIndex(of:)` must send every page where `apply(to:)` puts it.
    @Test func newIndexAgreesWithApply() throws {
        let pages = (0..<5).map(PageSlot.source)
        let edits: [PageEdit] = [
            .insert(.template(.ruled), index: 2), .delete(index: 3),
            .move(from: 1, destination: 3), .move(from: 4, destination: 0), .move(from: 2, destination: 2)
        ]
        for edit in edits {
            let result = try edit.apply(to: pages)
            for (old, slot) in pages.enumerated() {
                #expect(edit.newIndex(of: old).map { result[$0] } == (result.contains(slot) ? slot : nil), "\(edit) page \(old)")
            }
        }
    }

    @Test func slotsAreStoredAsCompactJSON() throws {
        let pages: [PageSlot] = [.source(0), .template(.grid), .source(1)]
        let json = try JSONEncoder().encode(pages)
        #expect(String(bytes: json, encoding: .utf8) == #"[0,"grid",1]"#)
        #expect(try JSONDecoder().decode([PageSlot].self, from: json) == pages)
    }

    @Test func migrationFillsPagesOfExistingDocuments() throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v2")
        let pdfID = UUID()
        let notebookID = UUID()
        try queue.write { db in
            let insert = """
                INSERT INTO document (id, kind, title, template, pageCount, createdAt, updatedAt)
                VALUES (?, ?, ?, ?, ?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000')
                """
            try db.execute(sql: insert, arguments: [pdfID, "pdf", "Paper", nil, 3])
            try db.execute(sql: insert, arguments: [notebookID, "notebook", "Lab", "cornell", 2])
        }

        let db = try AppDatabase(queue)

        #expect(try db.document(pdfID)?.pages == [.source(0), .source(1), .source(2)])
        #expect(try db.document(notebookID)?.pages == [.template(.cornell), .template(.cornell)])
    }

    @Test func pageEditsPersistAndKeepPageDataWithItsPage() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-pages-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let files = DocumentFiles(root: sandbox)
        let db = try AppDatabase.inMemory()
        let pdf = try db.addPDF(id: UUID(), title: "Paper", pageCount: 3)
        #expect(pdf.pages == [.source(0), .source(1), .source(2)])
        for page in 0..<3 {
            try files.saveInk(Data([UInt8(page)]), for: pdf.id, page: page)
        }
        try writeAnnotations(Data([11]), page: 1, of: pdf.id, in: files)

        // A grid page before page 2, then the first page to the end, then delete original page 2.
        try db.editPages(pdf.id, .insert(.template(.grid), index: 1), files: files)
        try db.editPages(pdf.id, .move(from: 0, destination: 3), files: files)
        let edited = try db.editPages(pdf.id, .delete(index: 1), files: files)

        #expect(edited.pages == [.template(.grid), .source(2), .source(0)])
        #expect(try db.document(pdf.id)?.pages == edited.pages)
        #expect(edited.pageCount == 3)
        #expect(try files.loadInk(for: pdf.id, page: 0) == nil)
        #expect(try files.loadInk(for: pdf.id, page: 1) == Data([2]))
        #expect(try files.loadInk(for: pdf.id, page: 2) == Data([0]))
        #expect(try files.loadInk(for: pdf.id, page: 3) == nil)
        let annotations = sandbox.appending(path: "annotations/\(pdf.id.uuidString)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: annotations.path(percentEncoded: false)).isEmpty)
    }

    @Test func movingRenumbersAnnotationsWithoutOverwriting() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-renumber-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let files = DocumentFiles(root: sandbox)
        let id = UUID()
        for page in 0..<4 {
            try writeAnnotations(Data([UInt8(page)]), page: page, of: id, in: files)
        }

        try files.renumberPages(for: id, PageEdit.move(from: 3, destination: 0).newIndex(of:))

        for (page, original) in [3, 0, 1, 2].enumerated() {
            let url = sandbox.appending(path: "annotations/\(id.uuidString)/\(page).data")
            #expect(try Data(contentsOf: url) == Data([UInt8(original)]))
        }
        try files.removeFiles(for: id)
        #expect(!FileManager.default.fileExists(atPath: sandbox.appending(path: "annotations/\(id.uuidString)").path()))
    }

    @Test func editingAMissingDocumentFails() throws {
        let db = try AppDatabase.inMemory()
        let files = DocumentFiles(root: FileManager.default.temporaryDirectory.appending(path: "noteinone-\(UUID().uuidString)"))
        #expect(throws: PageEditError.missingDocument) { try db.editPages(UUID(), .delete(index: 0), files: files) }
    }

    private func writeAnnotations(_ data: Data, page: Int, of id: UUID, in files: DocumentFiles) throws {
        let directory = files.root.appending(path: "annotations/\(id.uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: "\(page).data"))
    }
}
