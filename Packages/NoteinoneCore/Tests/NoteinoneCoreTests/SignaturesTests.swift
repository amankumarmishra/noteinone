import Foundation
import Testing
@testable import NoteinoneCore

struct SignaturesTests {
    private let letter = CGRect(x: 0, y: 0, width: 612, height: 792)

    @Test func signaturesAreSavedAppWideAndCanBeDeleted() throws {
        let sandbox = FileManager.default.temporaryDirectory.appending(path: "noteinone-signatures-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let files = DocumentFiles(root: sandbox)
        let first = UUID()
        let second = UUID()

        #expect(try files.signatureIDs().isEmpty)
        try files.saveSignature(Data([1]), as: first)
        try files.saveSignature(Data([2, 3]), as: second)
        try Data("not a signature".utf8).write(to: sandbox.appending(path: "signatures/notes.txt"))

        #expect(Set(try files.signatureIDs()) == [first, second])
        #expect(try files.loadSignature(second) == Data([2, 3]))
        #expect(files.signatureURL(for: first).path(percentEncoded: false).hasSuffix("signatures/\(first.uuidString).drawing"))

        try files.removeSignature(first)
        try files.removeSignature(first) // removing twice is harmless
        #expect(try files.signatureIDs() == [second])
    }

    @Test func aPlacedSignatureIsCentredOnTheTapAtAThirdOfThePageWidth() {
        let placed = rect(CGRect(x: 10, y: 20, width: 300, height: 100), placedAt: CGPoint(x: 306, y: 396))

        #expect(isClose(placed.width, 612 * 0.3))
        #expect(isClose(placed.height, 612 * 0.3 / 3))
        #expect(isClose(placed.midX, 306))
        #expect(isClose(placed.midY, 396))
    }

    @Test func aTallSignatureIsLimitedToATenthOfThePageHeight() {
        let placed = rect(CGRect(x: 0, y: 0, width: 50, height: 200), placedAt: CGPoint(x: 306, y: 396))

        #expect(isClose(placed.height, 79.2))
        #expect(isClose(placed.width, 19.8))
    }

    @Test func aSignatureTappedNearTheEdgeStaysOnThePage() {
        let placed = rect(CGRect(x: 0, y: 0, width: 300, height: 100), placedAt: CGPoint(x: 600, y: 5))

        #expect(isClose(placed.maxX, letter.maxX))
        #expect(isClose(placed.minY, letter.minY))
    }

    private func rect(_ signature: CGRect, placedAt point: CGPoint) -> CGRect {
        let (scale, offset) = SignaturePlacement.fit(signature, at: point, in: letter)
        return CGRect(
            x: signature.minX * scale + offset.x, y: signature.minY * scale + offset.y,
            width: signature.width * scale, height: signature.height * scale
        )
    }

    private func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }
}
