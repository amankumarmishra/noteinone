import Foundation
import GRDB

public enum LibraryFilter: Hashable, Sendable {
    case all, recent, favorites, unfiled
    case folder(UUID)
    case tag(UUID)
}

public enum LibraryError: Error, Equatable, LocalizedError {
    case emptyName
    case duplicateTag(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName: "A name can't be empty."
        case .duplicateTag(let name): "A tag named “\(name)” already exists."
        }
    }
}

/// Read queries, written as functions of `Database` so the app can observe them with `ValueObservation`.
public enum Library {
    static let recentLimit = 20

    public static func items(_ db: Database, filter: LibraryFilter) throws -> [LibraryEntry] {
        let byUpdate = Document.Columns.updatedAt.desc
        let request: QueryInterfaceRequest<Document> = switch filter {
        case .all:
            Document.order(byUpdate)
        case .recent:
            Document.filter(Document.Columns.openedAt != nil).order(Document.Columns.openedAt.desc).limit(recentLimit)
        case .favorites:
            Document.filter(Document.Columns.isFavorite).order(byUpdate)
        case .unfiled:
            Document.filter(Document.Columns.folderID == nil).order(byUpdate)
        case .folder(let id):
            Document.filter(Document.Columns.folderID == id).order(byUpdate)
        case .tag(let id):
            Document.joining(required: Document.documentTags.filter(DocumentTag.Columns.tagID == id)).order(byUpdate)
        }
        return try request
            .including(all: Document.tags.order(Tag.Columns.name))
            .asRequest(of: LibraryEntry.self)
            .fetchAll(db)
    }

    public static func folders(_ db: Database) throws -> [Folder] {
        try Folder.order(Column("name").collating(.localizedCaseInsensitiveCompare)).fetchAll(db)
    }

    public static func tags(_ db: Database) throws -> [Tag] {
        try Tag.order(Tag.Columns.name.collating(.localizedCaseInsensitiveCompare)).fetchAll(db)
    }
}

/// A folder with its subfolders, shaped for `OutlineGroup` (`children` is nil for a leaf).
public struct FolderNode: Hashable, Identifiable, Sendable {
    public var folder: Folder
    public var children: [FolderNode]?
    public var id: UUID { folder.id }

    /// Builds the tree from a flat list, keeping the input order among siblings.
    public static func tree(_ folders: [Folder]) -> [FolderNode] {
        let byParent = Dictionary(grouping: folders, by: \.parentID)
        func nodes(under parent: UUID?) -> [FolderNode] {
            (byParent[parent] ?? []).map { folder in
                let children = nodes(under: folder.id)
                return FolderNode(folder: folder, children: children.isEmpty ? nil : children)
            }
        }
        return nodes(under: nil)
    }
}

// MARK: - Writes

extension AppDatabase {
    @discardableResult
    public func createFolder(named name: String, in parentID: UUID? = nil, now: Date = .now) throws -> Folder {
        let folder = Folder(id: UUID(), parentID: parentID, name: try validName(name), createdAt: now)
        try writer.write { try folder.insert($0) }
        return folder
    }

    public func renameFolder(_ id: UUID, to name: String) throws {
        let name = try validName(name)
        try writer.write { _ = try Folder.filter(id: id).updateAll($0, Column("name").set(to: name)) }
    }

    /// Deletes the folder and its subfolders. Their documents are kept and become unfiled.
    public func deleteFolder(_ id: UUID) throws {
        try writer.write { _ = try Folder.deleteOne($0, id: id) }
    }

    @discardableResult
    public func createNotebook(
        title: String, cover: Swatch, template: PageTemplate, in folderID: UUID? = nil, now: Date = .now
    ) throws -> Document {
        let document = Document(
            id: UUID(), folderID: folderID, kind: .notebook, title: try validName(title), cover: cover,
            template: template, pageCount: 1, isFavorite: false, hasWideMargin: false,
            createdAt: now, updatedAt: now, openedAt: nil
        )
        try writer.write { try document.insert($0) }
        return document
    }

    /// Records a PDF whose file was already stored with `DocumentFiles.importPDF(from:as:)` under the same id.
    @discardableResult
    public func addPDF(
        id: UUID, title: String, pageCount: Int, in folderID: UUID? = nil, now: Date = .now
    ) throws -> Document {
        let document = Document(
            id: id, folderID: folderID, kind: .pdf, title: try validName(title), cover: nil, template: nil,
            pageCount: pageCount, isFavorite: false, hasWideMargin: false,
            createdAt: now, updatedAt: now, openedAt: nil
        )
        try writer.write { try document.insert($0) }
        return document
    }

    public func renameDocument(_ id: UUID, to title: String, now: Date = .now) throws {
        let title = try validName(title)
        try writer.write {
            _ = try Document.filter(id: id).updateAll(
                $0, Document.Columns.title.set(to: title), Document.Columns.updatedAt.set(to: now)
            )
        }
    }

    public func setFavorite(_ id: UUID, _ isFavorite: Bool) throws {
        try writer.write { _ = try Document.filter(id: id).updateAll($0, Document.Columns.isFavorite.set(to: isFavorite)) }
    }

    public func moveDocument(_ id: UUID, to folderID: UUID?) throws {
        try writer.write { _ = try Document.filter(id: id).updateAll($0, Document.Columns.folderID.set(to: folderID)) }
    }

    public func document(_ id: UUID) throws -> Document? {
        try writer.read { try Document.fetchOne($0, id: id) }
    }

    /// Appends a blank page to a notebook and returns the new page count.
    @discardableResult
    public func addNotebookPage(_ id: UUID, now: Date = .now) throws -> Int {
        try writer.write { db in
            _ = try Document.filter(id: id).updateAll(
                db, Document.Columns.pageCount += 1, Document.Columns.updatedAt.set(to: now)
            )
            return try Int.fetchOne(db, Document.select(Document.Columns.pageCount).filter(id: id)) ?? 0
        }
    }

    /// Inserts a blank page into a notebook of `pageCount` pages at `index` (`pageCount` appends),
    /// moving later pages' ink along with them. Returns the new page count.
    @discardableResult
    public func insertNotebookPage(_ id: UUID, at index: Int, pageCount: Int, files: DocumentFiles) throws -> Int {
        precondition((0...pageCount).contains(index), "Page \(index) is outside 0...\(pageCount)")
        try files.shiftInk(for: id, pages: index..<pageCount, by: 1)
        do {
            return try addNotebookPage(id)
        } catch {
            try? files.shiftInk(for: id, pages: (index + 1)..<(pageCount + 1), by: -1)
            throw error
        }
    }

    public func setWideMargin(_ id: UUID, _ isOn: Bool) throws {
        try writer.write { _ = try Document.filter(id: id).updateAll($0, Document.Columns.hasWideMargin.set(to: isOn)) }
    }

    /// Records a content change, such as saved ink, so the document moves to the top of the library.
    public func markEdited(_ id: UUID, at now: Date = .now) throws {
        try writer.write { _ = try Document.filter(id: id).updateAll($0, Document.Columns.updatedAt.set(to: now)) }
    }

    public func markOpened(_ id: UUID, at now: Date = .now) throws {
        try writer.write { _ = try Document.filter(id: id).updateAll($0, Document.Columns.openedAt.set(to: now)) }
    }

    /// Removes the database row only. The caller also removes the files with `DocumentFiles.removeFiles(for:)`.
    public func deleteDocument(_ id: UUID) throws {
        try writer.write { _ = try Document.deleteOne($0, id: id) }
    }

    @discardableResult
    public func createTag(named name: String, color: Swatch) throws -> Tag {
        let tag = Tag(id: UUID(), name: try validName(name), color: color)
        try writer.write { db in
            if try Tag.filter(Tag.Columns.name.collating(.nocase) == tag.name).fetchCount(db) > 0 {
                throw LibraryError.duplicateTag(tag.name)
            }
            try tag.insert(db)
        }
        return tag
    }

    public func deleteTag(_ id: UUID) throws {
        try writer.write { _ = try Tag.deleteOne($0, id: id) }
    }

    public func setTag(_ tagID: UUID, on documentID: UUID, _ isOn: Bool) throws {
        let link = DocumentTag(documentID: documentID, tagID: tagID)
        try writer.write { db in
            if isOn { try link.insert(db, onConflict: .ignore) } else { _ = try link.delete(db) }
        }
    }

    private func validName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LibraryError.emptyName }
        return trimmed
    }
}
