import Foundation

/// A markup the user added to a page: a text highlight, underline or strikethrough, a sticky note, a text box or a callout.
/// Stored beside the document (see `DocumentFiles`) and turned into PDF annotations when the document is shown or exported.
public struct PageAnnotation: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case highlight, underline, strikethrough, note, textBox, callout

        /// Text markup follows the text it was made on; the other kinds can be moved and carry text.
        public var isTextMarkup: Bool {
            self == .highlight || self == .underline || self == .strikethrough
        }
    }

    public var id: UUID
    public var kind: Kind
    public var colour: Swatch
    /// In page space (PDF points, bottom-left origin): the note icon or the text box; for text markup, all its lines.
    public var bounds: CGRect
    /// Text markup only: one rect per marked line of text.
    public var lines: [CGRect]
    public var text: String
    /// Callouts only: the point the arrow points at.
    public var anchor: CGPoint?

    public init(
        id: UUID = UUID(), kind: Kind, colour: Swatch, bounds: CGRect,
        lines: [CGRect] = [], text: String = "", anchor: CGPoint? = nil
    ) {
        self.id = id
        self.kind = kind
        self.colour = colour
        self.bounds = bounds
        self.lines = lines
        self.text = text
        self.anchor = anchor
    }

    /// Where a callout's arrow leaves its box: the point on the box nearest the anchor.
    public var calloutStart: CGPoint? {
        anchor.map { CGPoint(x: min(max($0.x, bounds.minX), bounds.maxX), y: min(max($0.y, bounds.minY), bounds.maxY)) }
    }
}
