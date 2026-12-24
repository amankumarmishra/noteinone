import Foundation
import Testing
@testable import NoteinoneCore

struct DocumentFilesTests {
    @Test func importCopiesTheOriginalAndRemoveCleansUp() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-files-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        let source = sandbox.appending(path: "Lecture.pdf")
        try Data("%PDF-1.7 sample".utf8).write(to: source)
        let files = DocumentFiles(root: sandbox.appending(path: "library"))
        let id = UUID()

        let stored = try files.importPDF(from: source, as: id)

        #expect(stored == files.pdfURL(for: id))
        #expect(try Data(contentsOf: stored) == Data(contentsOf: source))
        #expect(FileManager.default.fileExists(atPath: source.path(percentEncoded: false)))

        try files.removeFiles(for: id)
        #expect(!FileManager.default.fileExists(atPath: files.directory(for: id).path(percentEncoded: false)))
        try files.removeFiles(for: id) // removing twice is harmless
    }

    @Test func insertingANotebookPageKeepsInkWithItsPage() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-insert-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let files = DocumentFiles(root: sandbox)
        let db = try AppDatabase.inMemory()
        let notebook = try db.createNotebook(title: "Lab", cover: .blue, template: .ruled)
        try db.addNotebookPage(notebook.id)
        try db.addNotebookPage(notebook.id)
        for page in 0..<3 {
            try files.saveInk(Data([UInt8(page)]), for: notebook.id, page: page)
        }

        // Insert after page 1 (index 0), then append at the end.
        #expect(try db.insertNotebookPage(notebook.id, at: 1, pageCount: 3, files: files) == 4)
        #expect(try db.insertNotebookPage(notebook.id, at: 4, pageCount: 4, files: files) == 5)

        #expect(try db.document(notebook.id)?.pageCount == 5)
        #expect(try files.loadInk(for: notebook.id, page: 0) == Data([0]))
        #expect(try files.loadInk(for: notebook.id, page: 1) == nil)
        #expect(try files.loadInk(for: notebook.id, page: 2) == Data([1]))
        #expect(try files.loadInk(for: notebook.id, page: 3) == Data([2]))
        #expect(try files.loadInk(for: notebook.id, page: 4) == nil)
    }

    @Test func inkIsSavedPerPageAndRemovedWithTheDocument() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-ink-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let files = DocumentFiles(root: sandbox)
        let id = UUID()

        #expect(try files.loadInk(for: id, page: 0) == nil)
        try files.saveInk(Data([1, 2, 3]), for: id, page: 0)
        try files.saveInk(Data([4]), for: id, page: 7)
        #expect(try files.loadInk(for: id, page: 0) == Data([1, 2, 3]))
        #expect(try files.loadInk(for: id, page: 7) == Data([4]))

        try files.saveInk(nil, for: id, page: 7)
        #expect(try files.loadInk(for: id, page: 7) == nil)

        try files.removeFiles(for: id)
        #expect(try files.loadInk(for: id, page: 0) == nil)
    }

    @Test func formValuesAreStoredBesideTheUntouchedOriginal() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-form-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        let source = sandbox.appending(path: "Form.pdf")
        let original = Data("%PDF-1.7 form".utf8)
        try original.write(to: source)
        let files = DocumentFiles(root: sandbox.appending(path: "library"))
        let id = UUID()
        try files.importPDF(from: source, as: id)
        let values = ["name": "Ada Lovelace", "agree": "Yes", "plan": "Pro", "notes": "line one\nline two"]

        #expect(try files.loadFormValues(for: id).isEmpty)
        try files.saveFormValues(values, for: id)

        #expect(try files.loadFormValues(for: id) == values)
        #expect(files.formURL(for: id).deletingLastPathComponent() == files.pdfURL(for: id).deletingLastPathComponent())
        #expect(try Data(contentsOf: files.pdfURL(for: id)) == original)

        try files.saveFormValues([:], for: id)
        #expect(!FileManager.default.fileExists(atPath: files.formURL(for: id).path(percentEncoded: false)))
        #expect(try files.loadFormValues(for: id).isEmpty)

        try files.saveFormValues(values, for: id)
        try files.removeFiles(for: id)
        #expect(try files.loadFormValues(for: id).isEmpty)
    }
}
