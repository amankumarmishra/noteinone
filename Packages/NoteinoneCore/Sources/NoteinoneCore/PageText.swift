import Foundation
import GRDB

/// Where a page's text came from: the PDF's own text layer, or on-device recognition of a scanned page.
public enum PageTextSource: String, Codable, Sendable, DatabaseValueConvertible {
    case pdf, ocr
}

/// The searchable text of one PDF page. Rows are keyed by document and zero-based page index,
/// so moving or deleting pages must re-key or remove the matching rows.
public struct PageText: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public var documentID: UUID
    public var pageIndex: Int
    /// Empty when a scanned page has no readable text; the row still marks the page as done.
    public var text: String
    public var source: PageTextSource
    public var recognisedAt: Date

    public init(documentID: UUID, pageIndex: Int, text: String, source: PageTextSource, recognisedAt: Date = .now) {
        self.documentID = documentID
        self.pageIndex = pageIndex
        self.text = text
        self.source = source
        self.recognisedAt = recognisedAt
    }

    public enum Columns {
        public static let documentID = Column(CodingKeys.documentID)
        public static let pageIndex = Column(CodingKeys.pageIndex)
    }
}

extension AppDatabase {
    /// Saves page texts in one transaction, replacing any text already stored for the same pages.
    public func savePageText(_ pages: [PageText]) throws {
        try writer.write { db in
            for page in pages {
                try page.insert(db, onConflict: .replace)
            }
        }
    }

    /// The stored text of a document, in page order.
    public func pageText(of documentID: UUID) throws -> [PageText] {
        try writer.read { db in
            try PageText.filter(PageText.Columns.documentID == documentID).order(PageText.Columns.pageIndex).fetchAll(db)
        }
    }

    public func clearPageText(of documentID: UUID) throws {
        try writer.write { _ = try PageText.filter(PageText.Columns.documentID == documentID).deleteAll($0) }
    }

    /// Pages of `source.pdf` that have no stored text yet, in page order. Empty for notebooks and unknown documents.
    /// Text is keyed by source page, so reordering pages never invalidates it and inserted blank pages need none.
    /// Finished pages keep their row, so after an interruption this lists only the work that is left.
    public func pagesNeedingText(of documentID: UUID) throws -> [Int] {
        try writer.read { db in
            guard let document = try Document.fetchOne(db, id: documentID) else { return [] }
            return try Self.pagesNeedingText(of: document, in: db)
        }
    }

    /// PDFs that still have pages without stored text, oldest first.
    public func documentsNeedingText() throws -> [UUID] {
        try writer.read { db in
            try Document.filter(Column("kind") == DocumentKind.pdf).order(Column("createdAt")).fetchAll(db)
                .filter { try !Self.pagesNeedingText(of: $0, in: db).isEmpty }
                .map(\.id)
        }
    }

    private static func pagesNeedingText(of document: Document, in db: Database) throws -> [Int] {
        guard document.kind == .pdf else { return [] }
        let done = try Set(
            Int.fetchAll(db, PageText.select(PageText.Columns.pageIndex).filter(PageText.Columns.documentID == document.id))
        )
        let sourcePages = Set(document.pages.compactMap { slot -> Int? in
            if case .source(let index) = slot { index } else { nil }
        })
        return sourcePages.subtracting(done).sorted()
    }
}
