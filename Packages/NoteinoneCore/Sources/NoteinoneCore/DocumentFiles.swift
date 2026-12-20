import Foundation

/// File storage for imported documents: `<root>/docs/<id>/source.pdf`.
/// The imported original is never modified; annotations are stored beside it.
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

    public func removeFiles(for id: UUID) throws {
        let directory = directory(for: id)
        guard FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: directory)
    }
}
