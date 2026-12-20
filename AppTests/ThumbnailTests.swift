import PDFKit
import Testing
import UIKit
@testable import Noteinone

/// Renders real PDFs on the simulator: landscape slides and rotated pages must keep their shape and show content.
struct ThumbnailTests {
    private let card = CGSize(width: 360, height: 480)

    @Test func landscapeSlideKeepsItsShape() throws {
        let url = try makePDF(pageSize: CGSize(width: 960, height: 540))
        let image = try #require(LibraryModel.renderThumbnail(of: url, fitting: card))
        #expect(abs(image.size.width / image.size.height - 960 / 540) < 0.02, "Got \(image.size)")
        #expect(image.size.width <= card.width && image.size.height <= card.height)
        #expect(!isBlank(image))
    }

    @Test func portraitPageRotatedToLandscapeKeepsItsShape() throws {
        let url = try makePDF(pageSize: CGSize(width: 540, height: 960), rotation: 90)
        let image = try #require(LibraryModel.renderThumbnail(of: url, fitting: card))
        #expect(image.size.width > image.size.height, "Rotated page should be wide, got \(image.size)")
        #expect(!isBlank(image))
    }

    @Test func portraitPageStaysTall() throws {
        let url = try makePDF(pageSize: CGSize(width: 612, height: 792))
        let image = try #require(LibraryModel.renderThumbnail(of: url, fitting: card))
        #expect(abs(image.size.width / image.size.height - 612 / 792) < 0.02, "Got \(image.size)")
    }

    /// A page whose left half is black, so a correct render always has dark and light areas.
    private func makePDF(pageSize: CGSize, rotation: Int = 0) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        try renderer.writePDF(to: url) { context in
            context.beginPage()
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: pageSize.width / 2, height: pageSize.height))
        }
        if rotation != 0 {
            let pdf = try #require(PDFDocument(url: url))
            let page = try #require(pdf.page(at: 0))
            page.rotation = rotation
            #expect(pdf.write(to: url))
        }
        return url
    }

    private func isBlank(_ image: UIImage) -> Bool {
        let samples = [CGPoint(x: 0.25, y: 0.25), CGPoint(x: 0.25, y: 0.75), CGPoint(x: 0.75, y: 0.25), CGPoint(x: 0.75, y: 0.75)]
        return samples.allSatisfy { brightness(of: image, at: $0) > 0.5 }
    }

    /// Brightness from 0 (black) to 1 (white) at a point given as a fraction of the image size.
    private func brightness(of image: UIImage, at point: CGPoint) -> CGFloat {
        var pixel: [UInt8] = [0, 0, 0, 0]
        let space = CGColorSpaceCreateDeviceRGB()
        pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            UIGraphicsPushContext(context)
            let size = image.size
            image.draw(at: CGPoint(x: -size.width * point.x, y: -size.height * point.y))
            UIGraphicsPopContext()
        }
        return (CGFloat(pixel[0]) + CGFloat(pixel[1]) + CGFloat(pixel[2])) / (3 * 255)
    }
}
