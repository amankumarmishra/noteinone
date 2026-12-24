import Foundation
import GRDB

/// The library database. Every schema change is a new migration; shipped migrations are never edited.
public struct AppDatabase: Sendable {
    public let writer: any DatabaseWriter
    public var reader: any DatabaseReader { writer }

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// Opens (or creates) the on-disk library. WAL mode lets the UI read while a write is in progress.
    public static func open(at url: URL) throws -> AppDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return try AppDatabase(DatabasePool(path: url.path(percentEncoded: false)))
    }

    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue())
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "folder") { table in
                table.primaryKey("id", .blob)
                table.column("parentID", .blob).references("folder", onDelete: .cascade).indexed()
                table.column("name", .text).notNull()
                table.column("createdAt", .datetime).notNull()
            }
            try db.create(table: "document") { table in
                table.primaryKey("id", .blob)
                // Deleting a folder never deletes its documents: they become unfiled.
                table.column("folderID", .blob).references("folder", onDelete: .setNull).indexed()
                table.column("kind", .text).notNull()
                table.column("title", .text).notNull()
                table.column("cover", .text)
                table.column("template", .text)
                table.column("pageCount", .integer).notNull()
                table.column("isFavorite", .boolean).notNull().defaults(to: false)
                table.column("createdAt", .datetime).notNull()
                table.column("updatedAt", .datetime).notNull()
                table.column("openedAt", .datetime)
            }
            try db.create(table: "tag") { table in
                table.primaryKey("id", .blob)
                table.column("name", .text).notNull().unique().collate(.nocase)
                table.column("color", .text).notNull()
            }
            try db.create(table: "documentTag") { table in
                table.column("documentID", .blob).notNull().references("document", onDelete: .cascade)
                table.column("tagID", .blob).notNull().references("tag", onDelete: .cascade).indexed()
                table.primaryKey(["documentID", "tagID"])
            }
        }
        migrator.registerMigration("v2") { db in
            try db.alter(table: "document") { table in
                table.add(column: "hasWideMargin", .boolean).notNull().defaults(to: false)
            }
        }
        migrator.registerMigration("v3-pageMap", migrate: migratePageMap)
        migrator.registerMigration("v3-pageText") { db in
            try db.create(table: "pageText") { table in
                table.column("documentID", .blob).notNull().references("document", onDelete: .cascade)
                table.column("pageIndex", .integer).notNull()
                table.column("text", .text).notNull()
                table.column("source", .text).notNull()
                table.column("recognisedAt", .datetime).notNull()
                table.primaryKey(["documentID", "pageIndex"])
            }
        }
        return migrator
    }
}
