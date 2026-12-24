import Foundation

/// File storage: `<root>/docs/<id>/source.pdf` for imported PDFs, `<root>/docs/<id>/form.json` for filled-in form
/// values, `<root>/ink/<id>/<page>.drawing` for ink and `<root>/annotations/<id>/<page>.data` for annotations.
/// The imported original is never modified; page data is stored per page beside it, numbered in display order.
public struct DocumentFiles: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public func directory(for id: UUID) -> URL {
        root.appending(path: "docs/\(id.uuidString)", directoryHint: .isDirectory)
    }

    public func pdfURL(for id: UUID) -> URL {
        directory(for: id).appending(path: "source.pdf")
    }

    /// Copies the PDF into the library and returns its new location.
    @discardableResult
    public func importPDF(from source: URL, as id: UUID) throws -> URL {
        let destination = pdfURL(for: id)
        try FileManager.default.createDirectory(at: directory(for: id), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    public func formURL(for id: UUID) -> URL {
        directory(for: id).appending(path: "form.json")
    }

    /// Filled-in form values by field name; empty when nothing has been filled in yet.
    public func loadFormValues(for id: UUID) throws -> [String: String] {
        let url = formURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [:] }
        return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    }

    /// Writes atomically so a crash mid-save keeps the previous values. Empty values remove the file.
    public func saveFormValues(_ values: [String: String], for id: UUID) throws {
        let url = formURL(for: id)
        guard !values.isEmpty else { return try removeIfPresent(url) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: directory(for: id), withIntermediateDirectories: true)
        try encoder.encode(values).write(to: url, options: .atomic)
    }

    public func inkURL(for id: UUID, page: Int) -> URL {
        inkDirectory(for: id).appending(path: "\(page).drawing")
    }

    /// Returns nil when the page has no ink yet.
    public func loadInk(for id: UUID, page: Int) throws -> Data? {
        let url = inkURL(for: id, page: page)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        return try Data(contentsOf: url)
    }

    /// Writes atomically so a crash mid-save keeps the previous drawing. `nil` removes the page's ink.
    public func saveInk(_ data: Data?, for id: UUID, page: Int) throws {
        let url = inkURL(for: id, page: page)
        guard let data else { return try removeIfPresent(url) }
        try FileManager.default.createDirectory(at: inkDirectory(for: id), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// Renumbers every page's files (ink and annotations) after a page edit: the files of page `old` move to
    /// `newIndex(old)`, or are deleted when it is nil. Moves go through temporary names so none is overwritten.
    public func renumberPages(for id: UUID, _ newIndex: (Int) -> Int?) throws {
        // shortcut: a crash between the two passes leaves `.renumbering` files behind; recover them if that is seen.
        let manager = FileManager.default
        for folder in Self.pageFolders {
            let directory = pageDirectory(folder, for: id)
            guard manager.fileExists(atPath: directory.path(percentEncoded: false)) else { continue }
            var staged: [(from: URL, to: URL)] = []
            for file in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                guard let page = Int(file.deletingPathExtension().lastPathComponent) else { continue }
                guard let target = newIndex(page) else {
                    try manager.removeItem(at: file)
                    continue
                }
                guard target != page else { continue }
                let temporary = file.appendingPathExtension("renumbering")
                try manager.moveItem(at: file, to: temporary)
                staged.append((temporary, directory.appending(path: "\(target).\(file.pathExtension)")))
            }
            for move in staged {
                try manager.moveItem(at: move.from, to: move.to)
            }
        }
    }

    public func annotationsURL(for id: UUID, page: Int) -> URL {
        annotationsDirectory(for: id).appending(path: "\(page).data")
    }

    /// The page's markup, as JSON-encoded `PageAnnotation`s. Empty when the page has none.
    public func loadAnnotations(for id: UUID, page: Int) throws -> [PageAnnotation] {
        let url = annotationsURL(for: id, page: page)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        return try JSONDecoder().decode([PageAnnotation].self, from: Data(contentsOf: url))
    }

    /// Writes atomically, like ink. An empty list removes the page's file.
    public func saveAnnotations(_ annotations: [PageAnnotation], for id: UUID, page: Int) throws {
        let url = annotationsURL(for: id, page: page)
        guard !annotations.isEmpty else { return try removeIfPresent(url) }
        try FileManager.default.createDirectory(at: annotationsDirectory(for: id), withIntermediateDirectories: true)
        try JSONEncoder().encode(annotations).write(to: url, options: .atomic)
    }

    public func removeFiles(for id: UUID) throws {
        try removeIfPresent(directory(for: id))
        for folder in Self.pageFolders {
            try removeIfPresent(pageDirectory(folder, for: id))
        }
    }

    /// Folders holding one file per page, named `<folder>/<id>/<page>.<extension>`.
    static let pageFolders = ["ink", "annotations"]

    private func pageDirectory(_ folder: String, for id: UUID) -> URL {
        root.appending(path: "\(folder)/\(id.uuidString)", directoryHint: .isDirectory)
    }

    private func inkDirectory(for id: UUID) -> URL {
        pageDirectory("ink", for: id)
    }

    private func annotationsDirectory(for id: UUID) -> URL {
        pageDirectory("annotations", for: id)
    }

    func removeIfPresent(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
