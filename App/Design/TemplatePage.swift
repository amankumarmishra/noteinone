import NoteinoneCore
import SwiftUI

/// A blank notebook page preview, drawn with the same code as the pages in the reader.
struct TemplatePage: View {
    let template: PageTemplate

    var body: some View {
        Canvas { context, size in
            context.withCGContext { template.drawLines(in: $0, size: size) }
        }
        .background(Color.paper)
        .accessibilityLabel("\(template.name) page")
    }
}

extension PageTemplate {
    /// Draws the template's lines with a top-left origin. Spacing scales with width so previews match full pages.
    func drawLines(in context: CGContext, size: CGSize) {
        let gap = size.width / 24
        let rule = UIColor(Color(hex: 0xC9D6EE)).cgColor
        context.setLineWidth(max(size.width / 600, 0.5))
        switch self {
        case .blank:
            return
        case .ruled:
            addHorizontalLines(to: context, size: size, from: gap * 2, gap: gap)
            stroke(context, color: rule)
        case .grid:
            // 5 mm squares (43 across a Letter page) in hairline, pale blue-grey lines, so ink stands out on top.
            let cell = size.width / 43
            addHorizontalLines(to: context, size: size, from: cell, gap: cell)
            for x in stride(from: cell, to: size.width, by: cell) {
                context.move(to: CGPoint(x: x, y: 0))
                context.addLine(to: CGPoint(x: x, y: size.height))
            }
            context.setLineWidth(max(size.width / 1224, 0.25)) // 0.5 pt on a full page
            stroke(context, color: UIColor(Color(hex: 0xDDE4EB)).cgColor)
        case .dot:
            let radius = max(size.width / 600, 0.6)
            context.setFillColor(UIColor(Color(hex: 0xAAAAAA)).cgColor)
            for x in stride(from: gap, to: size.width, by: gap) {
                for y in stride(from: gap, to: size.height, by: gap) {
                    context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            }
        case .cornell:
            let header = gap * 3
            let summaryTop = size.height * 0.8
            addHorizontalLines(to: context, size: size, from: header + gap, gap: gap, until: summaryTop)
            stroke(context, color: rule)
            context.move(to: CGPoint(x: 0, y: header))
            context.addLine(to: CGPoint(x: size.width, y: header))
            context.move(to: CGPoint(x: size.width * 0.3, y: header))
            context.addLine(to: CGPoint(x: size.width * 0.3, y: summaryTop))
            context.move(to: CGPoint(x: 0, y: summaryTop))
            context.addLine(to: CGPoint(x: size.width, y: summaryTop))
            context.setLineWidth(max(size.width / 400, 1))
            stroke(context, color: UIColor(Color(hex: 0xD96C6C)).cgColor)
        }
    }

    private func addHorizontalLines(
        to context: CGContext, size: CGSize, from top: CGFloat, gap: CGFloat, until bottom: CGFloat? = nil
    ) {
        for y in stride(from: top, to: bottom ?? size.height, by: gap) {
            context.move(to: CGPoint(x: 0, y: y))
            context.addLine(to: CGPoint(x: size.width, y: y))
        }
    }

    private func stroke(_ context: CGContext, color: CGColor) {
        context.setStrokeColor(color)
        context.strokePath()
    }
}
