import Foundation
import GRDB
import NoteinoneCore
import Observation
import PDFKit
import UIKit

/// Library state for the UI. Reads are live database observations; writes go through `AppDatabase`.
@MainActor @Observable
final class LibraryModel {
    private(set) var items: [LibraryEntry] = []
    private(set) var folders: [Folder] = []
    private(set) var tags: [Tag] = []
    var filter: LibraryFilter = .all {
        didSet { observeItems() }
    }
    var errorMessage: String?

    let database: AppDatabase
    let files: DocumentFiles
    let textRecognizer: TextRecognizer
    @ObservationIgnored private var itemsTask: Task<Void, Never>?
    private let thumbnails = NSCache<NSUUID, UIImage>()

    init(database: AppDatabase, files: DocumentFiles) {
        self.database = database
        self.files = files
        textRecognizer = TextRecognizer(database: database, files: files)
        observeItems()
        observeSidebar()
        textRecognizer.resumeUnfinished()
    }

    /// The library lives in Application Support: private to the app and included in device backups.
    static func openDefault() throws -> LibraryModel {
        let root = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Noteinone", directoryHint: .isDirectory)
        return LibraryModel(
            database: try AppDatabase.open(at: root.appending(path: "library.sqlite")),
            files: DocumentFiles(root: root)
        )
    }

    var folderTree: [FolderNode] { FolderNode.tree(folders) }

    var title: String {
        switch filter {
        case .all: "All documents"
        case .recent: "Recent"
        case .favorites: "Favourites"
        case .unfiled: "Unfiled"
        case .folder(let id): folders.first { $0.id == id }?.name ?? "Folder"
        case .tag(let id): tags.first { $0.id == id }.map { "#\($0.name)" } ?? "Tag"
        }
    }

    /// New documents land in the folder being viewed.
    private var currentFolderID: UUID? {
        if case .folder(let id) = filter { id } else { nil }
    }

    // MARK: Observation

    private func observeItems() {
        itemsTask?.cancel()
        let filter = filter
        let observation = ValueObservation.tracking { try Library.items($0, filter: filter) }
        itemsTask = Task { [weak self, database] in
            do {
                for try await items in observation.values(in: database.reader) {
                    self?.items = items
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeSidebar() {
        let observation = ValueObservation.tracking { db in
            (try Library.folders(db), try Library.tags(db))
        }
        Task { [weak self, database] in
            do {
                for try await (folders, tags) in observation.values(in: database.reader) {
                    self?.folders = folders
                    self?.tags = tags
                    self?.resetFilterIfRemoved()
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func resetFilterIfRemoved() {
        switch filter {
        case .folder(let id) where !folders.contains(where: { $0.id == id }),
             .tag(let id) where !tags.contains(where: { $0.id == id }):
            filter = .all
        default:
            break
        }
    }

    // MARK: Actions

    /// Runs a library action, showing its error instead of throwing. Returns nil when it failed.
    @discardableResult
    private func perform<T>(_ action: () throws -> T) -> T? {
        do {
            return try action()
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func createNotebook(title: String, cover: Swatch, template: PageTemplate) {
        perform { try database.createNotebook(title: title, cover: cover, template: template, in: currentFolderID) }
    }

    func importPDFs(_ urls: [URL]) {
        for url in urls {
            perform { try importPDF(url) }
        }
    }

    // shortcut: copies and opens the PDF on the main actor; move off-main if large imports stall the UI.
    private func importPDF(_ url: URL) throws {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        let id = UUID()
        let stored = try files.importPDF(from: url, as: id)
        do {
            guard let pdf = PDFDocument(url: stored) else { throw ImportError.unreadable(url.lastPathComponent) }
            try database.addPDF(
                id: id, title: url.deletingPathExtension().lastPathComponent, pageCount: pdf.pageCount, in: currentFolderID
            )
        } catch {
            try? files.removeFiles(for: id)
            throw error
        }
        textRecognizer.enqueue(id)
    }

    func rename(_ document: Document, to title: String) {
        perform { try database.renameDocument(document.id, to: title) }
    }

    func setFavorite(_ document: Document, _ isFavorite: Bool) {
        perform { try database.setFavorite(document.id, isFavorite) }
    }

    func move(_ document: Document, to folderID: UUID?) {
        perform { try database.moveDocument(document.id, to: folderID) }
    }

    func markOpened(_ document: Document) {
        perform { try database.markOpened(document.id) }
    }

    func markEdited(_ id: UUID) {
        perform { try database.markEdited(id) }
    }

    func document(_ id: UUID) -> Document? {
        perform { try database.document(id) } ?? nil
    }

    /// Returns the new page count, or nil when it failed.
    func insertNotebookPage(_ id: UUID, at index: Int, pageCount: Int) -> Int? {
        perform { try database.insertNotebookPage(id, at: index, pageCount: pageCount, files: files) }
    }

    /// Returns whether the change was saved.
    func setWideMargin(_ id: UUID, _ isOn: Bool) -> Bool {
        perform { try database.setWideMargin(id, isOn) } != nil
    }

    func delete(_ document: Document) {
        perform {
            try database.deleteDocument(document.id)
            try files.removeFiles(for: document.id)
        }
        thumbnails.removeObject(forKey: document.id as NSUUID)
    }

    func setTag(_ tag: Tag, on document: Document, _ isOn: Bool) {
        perform { try database.setTag(tag.id, on: document.id, isOn) }
    }

    /// Creates a tag with the next unused colour and, when given, applies it to a document.
    func createTag(named name: String, for document: Document? = nil) {
        let used = Set(tags.map(\.color))
        let color = Swatch.allCases.first { !used.contains($0) } ?? Swatch.allCases[tags.count % Swatch.allCases.count]
        perform {
            let tag = try database.createTag(named: name, color: color)
            if let document { try database.setTag(tag.id, on: document.id, true) }
        }
    }

    func deleteTag(_ tag: Tag) {
        perform { try database.deleteTag(tag.id) }
    }

    func createFolder(named name: String, in parentID: UUID?) {
        perform { try database.createFolder(named: name, in: parentID) }
    }

    func renameFolder(_ folder: Folder, to name: String) {
        perform { try database.renameFolder(folder.id, to: name) }
    }

    func deleteFolder(_ folder: Folder) {
        perform { try database.deleteFolder(folder.id) }
    }

    // MARK: Thumbnails

    func thumbnail(for id: UUID) async -> UIImage? {
        if let cached = thumbnails.object(forKey: id as NSUUID) { return cached }
        let url = files.pdfURL(for: id)
        let image = await Task.detached(priority: .utility) {
            Self.renderThumbnail(of: url, fitting: CGSize(width: 360, height: 480))
        }.value
        if let image { thumbnails.setObject(image, forKey: id as NSUUID) }
        return image
    }

    /// Renders the first page at its real shape: rotation applied, scaled to fit without stretching or cropping.
    nonisolated static func renderThumbnail(of url: URL, fitting bounds: CGSize) -> UIImage? {
        guard let page = PDFDocument(url: url)?.page(at: 0) else { return nil }
        let size = PageGeometry.fittedSize(of: page.bounds(for: .cropBox).size, rotation: page.rotation, in: bounds)
        guard size != .zero else { return nil }
        return page.thumbnail(of: size, for: .cropBox)
    }
}

enum ImportError: LocalizedError {
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let name): "“\(name)” isn't a readable PDF."
        }
    }
}
