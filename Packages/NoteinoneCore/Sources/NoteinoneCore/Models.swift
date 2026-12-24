import Foundation
import GRDB

/// Named colours shared by notebook covers and tags. The app maps each case to a design-system colour.
public enum Swatch: String, Codable, CaseIterable, Sendable, DatabaseValueConvertible {
    case slate, blue, green, purple, red, orange, yellow, grey
}

/// Background pattern of a notebook page.
public enum PageTemplate: String, Codable, CaseIterable, Sendable, DatabaseValueConvertible {
    case blank, ruled, grid, dot, cornell
}

public enum DocumentKind: String, Codable, Sendable, DatabaseValueConvertible {
    case pdf, notebook
}

public struct Folder: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public var id: UUID
    public var parentID: UUID?
    public var name: String
    public var createdAt: Date
}

/// An imported PDF or a notebook. PDF bytes live on disk (see `DocumentFiles`), never in the database.
public struct Document: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public var id: UUID
    public var folderID: UUID?
    public var kind: DocumentKind
    public var title: String
    /// Notebooks only.
    public var cover: Swatch?
    /// Notebooks only.
    public var template: PageTemplate?
    public var pageCount: Int
    /// The pages in display order; always `pageCount` long. Change it with `AppDatabase.editPages`.
    public var pages: [PageSlot]
    public var isFavorite: Bool
    /// Extends every page to the right so there is room to write beside the content.
    public var hasWideMargin: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var openedAt: Date?

    public enum Columns {
        public static let folderID = Column(CodingKeys.folderID)
        public static let title = Column(CodingKeys.title)
        public static let isFavorite = Column(CodingKeys.isFavorite)
        public static let hasWideMargin = Column(CodingKeys.hasWideMargin)
        public static let pageCount = Column(CodingKeys.pageCount)
        public static let updatedAt = Column(CodingKeys.updatedAt)
        public static let openedAt = Column(CodingKeys.openedAt)
    }

    static let documentTags = hasMany(DocumentTag.self)
    static let tags = hasMany(Tag.self, through: documentTags, using: DocumentTag.tag)
}

public struct Tag: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public var id: UUID
    public var name: String
    public var color: Swatch

    public enum Columns {
        public static let name = Column(CodingKeys.name)
    }
}

struct DocumentTag: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    var documentID: UUID
    var tagID: UUID

    public enum Columns {
        public static let documentID = Column(CodingKeys.documentID)
        public static let tagID = Column(CodingKeys.tagID)
    }

    static let tag = belongsTo(Tag.self)
}

/// A library row: a document with its tags.
public struct LibraryEntry: Decodable, Hashable, Identifiable, Sendable, FetchableRecord {
    public var document: Document
    public var tags: [Tag]
    public var id: UUID { document.id }
}
