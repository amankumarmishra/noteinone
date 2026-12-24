import Foundation

/// The signature library: drawn signatures saved app-wide as `<root>/signatures/<id>.drawing`.
extension DocumentFiles {
    public func signatureURL(for id: UUID) -> URL {
        signaturesDirectory.appending(path: "\(id.uuidString).drawing")
    }

    /// Saved signatures, oldest first.
    public func signatureIDs() throws -> [UUID] {
        let directory = signaturesDirectory
        guard FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)) else { return [] }
        let urls = try FileManager.default
            .contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        let saved = try urls.compactMap { url -> (date: Date, id: UUID)? in
            guard url.pathExtension == "drawing", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else {
                return nil
            }
            let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return (date ?? .distantPast, id)
        }
        return saved.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }.map(\.id)
    }

    public func loadSignature(_ id: UUID) throws -> Data {
        try Data(contentsOf: signatureURL(for: id))
    }

    public func saveSignature(_ data: Data, as id: UUID) throws {
        try FileManager.default.createDirectory(at: signaturesDirectory, withIntermediateDirectories: true)
        try data.write(to: signatureURL(for: id), options: .atomic)
    }

    public func removeSignature(_ id: UUID) throws {
        try removeIfPresent(signatureURL(for: id))
    }

    private var signaturesDirectory: URL {
        root.appending(path: "signatures", directoryHint: .isDirectory)
    }
}

public enum SignaturePlacement {
    /// Fits a signature, whose strokes' bounds are `signature`, centred on `point`: about a third of the page wide but
    /// never taller than a tenth of it, and moved inward to stay on `page`. A stroke point `p` lands at `p * scale + offset`,
    /// all in the page canvas's points. (Core Graphics' affine transform isn't available to this package on Linux.)
    public static func fit(_ signature: CGRect, at point: CGPoint, in page: CGRect) -> (scale: CGFloat, offset: CGPoint) {
        let scale = min(page.width * 0.3 / max(signature.width, 1), page.height * 0.1 / max(signature.height, 1))
        let size = CGSize(width: signature.width * scale, height: signature.height * scale)
        let x = min(max(point.x - size.width / 2, page.minX), page.maxX - size.width)
        let y = min(max(point.y - size.height / 2, page.minY), page.maxY - size.height)
        return (scale, CGPoint(x: x - signature.minX * scale, y: y - signature.minY * scale))
    }
}
