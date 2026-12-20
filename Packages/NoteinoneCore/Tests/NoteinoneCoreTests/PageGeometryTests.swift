import Foundation
import Testing
@testable import NoteinoneCore

struct PageGeometryTests {
    private func fit(_ width: CGFloat, _ height: CGFloat, rotation: Int = 0) -> CGSize {
        PageGeometry.fittedSize(of: CGSize(width: width, height: height), rotation: rotation, in: CGSize(width: 360, height: 480))
    }

    @Test func landscapeSlideStaysWide() {
        // A 16:9 slide exported from PowerPoint.
        #expect(fit(960, 540) == CGSize(width: 360, height: 203))
    }

    @Test func portraitPageFillsTheCardWidth() {
        #expect(fit(612, 792) == CGSize(width: 360, height: 466))
    }

    @Test func rotatedPagesSwapTheirSides() {
        #expect(fit(612, 792, rotation: 90) == CGSize(width: 360, height: 278))
        #expect(fit(612, 792, rotation: 270) == CGSize(width: 360, height: 278))
        #expect(fit(612, 792, rotation: 180) == CGSize(width: 360, height: 466))
        // A landscape page stored as portrait and rotated for display.
        #expect(fit(540, 960, rotation: 90) == CGSize(width: 360, height: 203))
    }

    @Test func emptyPageHasNoSize() {
        #expect(fit(0, 0) == .zero)
    }
}
