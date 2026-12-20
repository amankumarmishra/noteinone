import Foundation
import GRDB
import Testing
@testable import NoteinoneCore

struct LibraryTests {
    let db: AppDatabase

    init() throws {
        db = try AppDatabase.inMemory()
    }

    private func items(_ filter: LibraryFilter) throws -> [LibraryEntry] {
        try db.reader.read { try Library.items($0, filter: filter) }
    }

    @Test func newestUpdatedDocumentsComeFirst() throws {
        try db.createNotebook(title: "Old", cover: .blue, template: .ruled, now: Date(timeIntervalSince1970: 1))
        try db.addPDF(id: UUID(), title: "New", pageCount: 12, now: Date(timeIntervalSince1970: 2))
        #expect(try items(.all).map(\.document.title) == ["New", "Old"])
    }

    @Test func namesAreTrimmedAndMustNotBeEmpty() throws {
        #expect(throws: LibraryError.emptyName) { try db.createFolder(named: "   ") }
        #expect(try db.createFolder(named: "  Biology ").name == "Biology")
    }

    @Test func favoritesAndRecentFilters() throws {
        let first = try db.createNotebook(title: "First", cover: .red, template: .grid)
        let second = try db.createNotebook(title: "Second", cover: .red, template: .grid)
        try db.setFavorite(first.id, true)
        try db.markOpened(first.id, at: Date(timeIntervalSince1970: 10))
        try db.markOpened(second.id, at: Date(timeIntervalSince1970: 20))

        #expect(try items(.favorites).map(\.id) == [first.id])
        #expect(try items(.recent).map(\.id) == [second.id, first.id])
    }

    @Test func tagsFilterAndAttachToItems() throws {
        let tagged = try db.createNotebook(title: "Tagged", cover: .green, template: .dot)
        try db.createNotebook(title: "Plain", cover: .green, template: .dot)
        let exam = try db.createTag(named: "exam", color: .red)
        let reading = try db.createTag(named: "reading", color: .blue)
        try db.setTag(reading.id, on: tagged.id, true)
        try db.setTag(exam.id, on: tagged.id, true)
        try db.setTag(exam.id, on: tagged.id, true) // idempotent

        let result = try items(.tag(exam.id))
        #expect(result.map(\.document.title) == ["Tagged"])
        #expect(result.first?.tags.map(\.name) == ["exam", "reading"])

        try db.setTag(exam.id, on: tagged.id, false)
        #expect(try items(.tag(exam.id)).isEmpty)
    }

    @Test func duplicateTagNamesAreRejectedIgnoringCase() throws {
        try db.createTag(named: "Exam", color: .red)
        #expect(throws: LibraryError.duplicateTag("exam")) { try db.createTag(named: "exam", color: .blue) }
    }

    @Test func deletingAFolderKeepsItsDocumentsAsUnfiled() throws {
        let parent = try db.createFolder(named: "Biology")
        let child = try db.createFolder(named: "Genetics", in: parent.id)
        let inParent = try db.createNotebook(title: "A", cover: .slate, template: .blank, in: parent.id)
        let inChild = try db.createNotebook(title: "B", cover: .slate, template: .blank, in: child.id)

        try db.deleteFolder(parent.id)

        #expect(try db.reader.read { try Library.folders($0) }.isEmpty)
        #expect(Set(try items(.unfiled).map(\.id)) == [inParent.id, inChild.id])
    }

    @Test func moveRenameAndDeleteDocument() throws {
        let folder = try db.createFolder(named: "Thesis")
        let doc = try db.createNotebook(title: "Draft", cover: .orange, template: .cornell)
        try db.moveDocument(doc.id, to: folder.id)
        try db.renameDocument(doc.id, to: "Chapter 2")
        #expect(try items(.folder(folder.id)).map(\.document.title) == ["Chapter 2"])

        try db.deleteDocument(doc.id)
        #expect(try items(.all).isEmpty)
    }

    @Test func notebookPagesMarginAndEditsAreSaved() throws {
        let doc = try db.createNotebook(title: "Lab", cover: .green, template: .grid, now: Date(timeIntervalSince1970: 1))
        let other = try db.createNotebook(title: "Other", cover: .green, template: .grid, now: Date(timeIntervalSince1970: 2))

        #expect(try db.addNotebookPage(doc.id) == 2)
        try db.setWideMargin(doc.id, true)
        #expect(try db.document(doc.id)?.pageCount == 2)
        #expect(try db.document(doc.id)?.hasWideMargin == true)

        try db.markEdited(other.id, at: Date(timeIntervalSince1970: 3))
        try db.markEdited(doc.id, at: Date(timeIntervalSince1970: 4))
        #expect(try items(.all).map(\.id) == [doc.id, other.id])
    }

    @Test func folderTreeNestsChildrenAndMarksLeaves() {
        let root = Folder(id: UUID(), parentID: nil, name: "Biology", createdAt: .now)
        let child = Folder(id: UUID(), parentID: root.id, name: "Genetics", createdAt: .now)
        let other = Folder(id: UUID(), parentID: nil, name: "Personal", createdAt: .now)

        let tree = FolderNode.tree([root, child, other])

        #expect(tree.map(\.folder.name) == ["Biology", "Personal"])
        #expect(tree[0].children?.map(\.folder.name) == ["Genetics"])
        #expect(tree[0].children?[0].children == nil)
        #expect(tree[1].children == nil)
    }

    @Test func libraryPersistsOnDisk() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "noteinone-\(UUID().uuidString)/library.sqlite")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try AppDatabase.open(at: url).createNotebook(title: "Kept", cover: .blue, template: .ruled)
        let reopened = try AppDatabase.open(at: url)
        #expect(try reopened.reader.read { try Library.items($0, filter: .all) }.map(\.document.title) == ["Kept"])
    }
}
