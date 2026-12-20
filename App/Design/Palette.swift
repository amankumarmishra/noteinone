import NoteinoneCore
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// Page paper. Stays light in dark mode so PDFs and ink keep their real colours.
    static let paper = Color(hex: 0xFFFFFF)
}

extension Swatch {
    var color: Color {
        switch self {
        case .slate: Color(hex: 0x2F4858)
        case .blue: Color(hex: 0x2456D6)
        case .green: Color(hex: 0x1F8A4C)
        case .purple: Color(hex: 0x7B4BD6)
        case .red: Color(hex: 0xD23B2E)
        case .orange: Color(hex: 0xE07A1F)
        case .yellow: Color(hex: 0xFFC53D)
        case .grey: Color(hex: 0x8B8D98)
        }
    }

    var name: String { rawValue.capitalized }
}

extension PageTemplate {
    var name: String { rawValue.capitalized }
}
