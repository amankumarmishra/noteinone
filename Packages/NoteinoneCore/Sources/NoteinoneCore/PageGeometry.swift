import Foundation

public enum PageGeometry {
    /// The size a page is shown at: its rotation (a multiple of 90 degrees) applied, then scaled to fit `bounds`
    /// without stretching or cropping. Landscape slides stay wide, rotated pages swap their sides.
    public static func fittedSize(of page: CGSize, rotation: Int, in bounds: CGSize) -> CGSize {
        let upright = rotation.isMultiple(of: 180) ? page : CGSize(width: page.height, height: page.width)
        guard upright.width > 0, upright.height > 0 else { return .zero }
        let scale = min(bounds.width / upright.width, bounds.height / upright.height)
        return CGSize(width: (upright.width * scale).rounded(), height: (upright.height * scale).rounded())
    }
}
