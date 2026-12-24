import Foundation
import GRDB

/// One page of a document in display order: a page of the imported PDF, or a page inserted from a template.
/// Stored as JSON in `document.pages`: a source page is its index, an inserted page its template name,
/// so `[0, "grid", 1]` is source page 1, a new grid page, then source page 2.
public enum PageSlot: Codable, Hashable, Sendable {
    case source(Int)
    case template(PageTemplate)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let index = try? container.decode(Int.self) {
            self = .source(index)
        } else {
            self = .template(try container.decode(PageTemplate.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .source(let index): try container.encode(index)
        case .template(let template): try container.encode(template)
        }
    }

    /// The pages of a document created before page maps existed: the PDF in its own order,
    /// or a notebook whose pages all use its template.
    static func defaultPages(kind: DocumentKind, template: PageTemplate?, count: Int) -> [PageSlot] {
        switch kind {
        case .pdf: (0..<count).map(PageSlot.source)
        case .notebook: Array(repeating: .template(template ?? .blank), count: count)
        }
    }
}

public enum PageEditError: Error, Equatable, LocalizedError {
    case missingDocument
    case pageOutOfRange(Int)
    case lastPage

    public var errorDescription: String? {
        switch self {
        case .missingDocument: "This document is no longer in your library."
        case .pageOutOfRange(let index): "There is no page \(index + 1)."
        case .lastPage: "A document needs at least one page."
        }
    }
}

/// A change to a document's page order. Moving puts the page at `destination` in the resulting order.
public enum PageEdit: Hashable, Sendable {
    case insert(PageSlot, index: Int)
    case move(from: Int, destination: Int)
    case delete(index: Int)

    /// Where the page now at `page` ends up, or nil when it is deleted. Defined for every index,
    /// so per-page files beyond the last page are renumbered consistently too.
    public func newIndex(of page: Int) -> Int? {
        switch self {
        case .insert(_, let index):
            return page < index ? page : page + 1
        case .delete(let index):
            if page == index { return nil }
            return page < index ? page : page - 1
        case .move(let from, let destination):
            if page == from { return destination }
            let withoutMoved = page > from ? page - 1 : page
            return withoutMoved < destination ? withoutMoved : withoutMoved + 1
        }
    }

    public func apply(to pages: [PageSlot]) throws -> [PageSlot] {
        var pages = pages
        switch self {
        case .insert(let slot, let index):
            guard (0...pages.count).contains(index) else { throw PageEditError.pageOutOfRange(index) }
            pages.insert(slot, at: index)
        case .delete(let index):
            guard pages.indices.contains(index) else { throw PageEditError.pageOutOfRange(index) }
            guard pages.count > 1 else { throw PageEditError.lastPage }
            pages.remove(at: index)
        case .move(let from, let destination):
            guard pages.indices.contains(from) else { throw PageEditError.pageOutOfRange(from) }
            guard pages.indices.contains(destination) else { throw PageEditError.pageOutOfRange(destination) }
            pages.insert(pages.remove(at: from), at: destination)
        }
        return pages
    }
}

extension AppDatabase {
    /// Applies a page edit and renumbers the per-page files to match, deleting a deleted page's files.
    /// Returns the updated document.
    @discardableResult
    public func editPages(_ id: UUID, _ edit: PageEdit, files: DocumentFiles, now: Date = .now) throws -> Document {
        try writer.write { db in
            guard var document = try Document.fetchOne(db, id: id) else { throw PageEditError.missingDocument }
            document.pages = try edit.apply(to: document.pages)
            document.pageCount = document.pages.count
            document.updatedAt = now
            try document.update(db)
            // Last, so a failed database write leaves the files untouched; a file failure rolls the row back.
            try files.renumberPages(for: id, edit.newIndex(of:))
            return document
        }
    }

    /// Adds `document.pages` and fills it for existing documents.
    static func migratePageMap(_ db: Database) throws {
        try db.alter(table: "document") { table in
            table.add(column: "pages", .jsonText).notNull().defaults(to: "[]")
        }
        let encoder = JSONEncoder()
        for row in try Row.fetchAll(db, sql: "SELECT id, kind, template, pageCount FROM document") {
            let pages = PageSlot.defaultPages(kind: row["kind"], template: row["template"], count: row["pageCount"])
            let json = String(bytes: try encoder.encode(pages), encoding: .utf8)
            try db.execute(sql: "UPDATE document SET pages = ? WHERE id = ?", arguments: [json, row["id"] as DatabaseValue])
        }
    }
}
