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

    /// Pages of a PDF that have no stored text yet, in page order. Empty for notebooks and unknown documents.
    /// Finished pages keep their row, so after an interruption this lists only the work that is left.
    public func pagesNeedingText(of documentID: UUID) throws -> [Int] {
        try writer.read { db in
            guard let document = try Document.fetchOne(db, id: documentID), document.kind == .pdf else { return [] }
            let done = try Set(
                Int.fetchAll(db, PageText.select(PageText.Columns.pageIndex).filter(PageText.Columns.documentID == documentID))
            )
            return (0..<document.pageCount).filter { !done.contains($0) }
        }
    }

    /// PDFs that still have pages without stored text, oldest first.
    public func documentsNeedingText() throws -> [UUID] {
        try writer.read { db in
            try UUID.fetchAll(db, sql: """
                SELECT id FROM document
                WHERE kind = ? AND pageCount > (SELECT COUNT(*) FROM pageText WHERE documentID = document.id)
                ORDER BY createdAt
                """, arguments: [DocumentKind.pdf])
        }
    }
}
