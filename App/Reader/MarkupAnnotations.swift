import NoteinoneCore
import PDFKit
import SwiftUI

extension PageAnnotation.Kind {
    static let textMarkup: [Self] = [.highlight, .underline, .strikethrough]
    static let placed: [Self] = [.note, .textBox, .callout]

    var title: String {
        switch self {
        case .highlight: "Highlight"
        case .underline: "Underline"
        case .strikethrough: "Strikethrough"
        case .note: "Sticky Note"
        case .textBox: "Text Box"
        case .callout: "Callout"
        }
    }

    var symbol: String {
        switch self {
        case .highlight: "highlighter"
        case .underline: "underline"
        case .strikethrough: "strikethrough"
        case .note: "note.text"
        case .textBox: "character.textbox"
        case .callout: "text.bubble"
        }
    }
}

extension PageAnnotation {
    static var textFont: UIFont { .systemFont(ofSize: 14) }

    /// The PDF annotations that show this markup, each named with its id so the reader can find them again.
    /// A callout is a text box plus an arrow.
    var pdfAnnotations: [PDFAnnotation] {
        let tint = UIColor(colour.color)
        var shown: [PDFAnnotation] = []
        switch kind {
        case .highlight, .underline, .strikethrough:
            let subtype: PDFAnnotationSubtype = switch kind {
            case .highlight: .highlight
            case .underline: .underline
            default: .strikeOut
            }
            let markup = PDFAnnotation(bounds: bounds, forType: subtype, withProperties: nil)
            // Relative to the annotation's origin; each line as top-left, top-right, bottom-left, bottom-right.
            markup.quadrilateralPoints = lines.flatMap { line in
                [CGPoint(x: line.minX, y: line.maxY), CGPoint(x: line.maxX, y: line.maxY),
                 CGPoint(x: line.minX, y: line.minY), CGPoint(x: line.maxX, y: line.minY)]
                    .map { NSValue(cgPoint: CGPoint(x: $0.x - bounds.minX, y: $0.y - bounds.minY)) }
            }
            markup.color = kind == .highlight ? tint.withAlphaComponent(0.4) : tint
            shown.append(markup)
        case .note:
            let note = PDFAnnotation(bounds: bounds, forType: .text, withProperties: nil)
            note.iconType = .note
            note.contents = text
            note.color = tint
            shown.append(note)
        case .textBox, .callout:
            let box = PDFAnnotation(bounds: bounds, forType: .freeText, withProperties: nil)
            box.contents = text
            box.font = Self.textFont
            box.fontColor = tint
            box.color = kind == .callout ? .white : .clear
            box.border = Self.border(width: kind == .callout ? 1 : 0)
            shown.append(box)
            if let anchor, let start = calloutStart {
                let frame = CGRect(
                    x: min(start.x, anchor.x), y: min(start.y, anchor.y),
                    width: abs(anchor.x - start.x), height: abs(anchor.y - start.y)
                ).insetBy(dx: -8, dy: -8)
                let arrow = PDFAnnotation(bounds: frame, forType: .line, withProperties: nil)
                arrow.startPoint = CGPoint(x: start.x - frame.minX, y: start.y - frame.minY)
                arrow.endPoint = CGPoint(x: anchor.x - frame.minX, y: anchor.y - frame.minY)
                arrow.endLineStyle = .openArrow
                arrow.color = tint
                arrow.border = Self.border(width: 1.5)
                shown.append(arrow)
            }
        }
        for annotation in shown {
            annotation.setValue(id.uuidString, forAnnotationKey: .name)
        }
        return shown
    }

    private static func border(width: CGFloat) -> PDFBorder {
        let border = PDFBorder()
        border.lineWidth = width
        return border
    }
}

extension PDFAnnotation {
    /// The id of the user's markup this annotation shows; nil for annotations that came with the PDF.
    var markupID: UUID? {
        (value(forAnnotationKey: .name) as? String).flatMap(UUID.init(uuidString:))
    }
}
