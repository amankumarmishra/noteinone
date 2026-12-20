import NoteinoneCore
import SwiftUI

/// A blank notebook page drawn with its template. Spacing scales with width so previews match full pages.
struct TemplatePage: View {
    let template: PageTemplate

    var body: some View {
        Canvas { context, size in
            let gap = size.width / 24
            switch template {
            case .blank:
                break
            case .ruled:
                context.stroke(horizontalLines(in: size, from: gap * 2, gap: gap), with: .color(Color(hex: 0xC9D6EE)))
            case .grid:
                var grid = horizontalLines(in: size, from: gap, gap: gap)
                for x in stride(from: gap, to: size.width, by: gap) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                context.stroke(grid, with: .color(Color(hex: 0xE0E0E0)))
            case .dot:
                let radius = max(size.width / 600, 0.6)
                for x in stride(from: gap, to: size.width, by: gap) {
                    for y in stride(from: gap, to: size.height, by: gap) {
                        let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                        context.fill(Path(ellipseIn: dot), with: .color(Color(hex: 0xAAAAAA)))
                    }
                }
            case .cornell:
                let header = gap * 3
                let summaryTop = size.height * 0.8
                let lines = horizontalLines(in: size, from: header + gap, gap: gap, until: summaryTop)
                context.stroke(lines, with: .color(Color(hex: 0xC9D6EE)))
                var frame = Path()
                frame.move(to: CGPoint(x: 0, y: header))
                frame.addLine(to: CGPoint(x: size.width, y: header))
                frame.move(to: CGPoint(x: size.width * 0.3, y: header))
                frame.addLine(to: CGPoint(x: size.width * 0.3, y: summaryTop))
                frame.move(to: CGPoint(x: 0, y: summaryTop))
                frame.addLine(to: CGPoint(x: size.width, y: summaryTop))
                context.stroke(frame, with: .color(Color(hex: 0xD96C6C)), lineWidth: max(size.width / 400, 1))
            }
        }
        .background(Color.paper)
        .accessibilityLabel("\(template.name) page")
    }

    private func horizontalLines(in size: CGSize, from top: CGFloat, gap: CGFloat, until bottom: CGFloat? = nil) -> Path {
        var path = Path()
        for y in stride(from: top, to: bottom ?? size.height, by: gap) {
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
        }
        return path
    }
}
