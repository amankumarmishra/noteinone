import Foundation

/// File storage: `<root>/docs/<id>/source.pdf` for imported PDFs, `<root>/docs/<id>/form.json` for filled-in form
/// values and `<root>/ink/<id>/<page>.drawing` for ink. The imported original is never modified; edits are stored beside it.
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

    /// Moves the ink of `pages` by `offset` page numbers, so ink stays with its page when pages are inserted.
    /// Works from the far end so no file is overwritten.
    public func shiftInk(for id: UUID, pages: Range<Int>, by offset: Int) throws {
        let order = offset > 0 ? Array(pages.reversed()) : Array(pages)
        for page in order {
            let source = inkURL(for: id, page: page)
            guard FileManager.default.fileExists(atPath: source.path(percentEncoded: false)) else { continue }
            try FileManager.default.moveItem(at: source, to: inkURL(for: id, page: page + offset))
        }
    }

    public func removeFiles(for id: UUID) throws {
        try removeIfPresent(directory(for: id))
        try removeIfPresent(inkDirectory(for: id))
    }

    private func inkDirectory(for id: UUID) -> URL {
        root.appending(path: "ink/\(id.uuidString)", directoryHint: .isDirectory)
    }

    func removeIfPresent(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
