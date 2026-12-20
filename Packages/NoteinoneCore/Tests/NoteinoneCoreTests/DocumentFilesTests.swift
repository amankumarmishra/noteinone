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
}
