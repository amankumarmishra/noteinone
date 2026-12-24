import Foundation

/// Hold-to-snap: a stroke that ends with the Pencil resting in place becomes a straight line.
public enum StraightLineSnap {
    /// How long the Pencil must rest at the end of a stroke.
    public static let holdDuration: TimeInterval = 0.5
    /// Movement still counted as resting, in canvas points; a hand never holds perfectly still.
    public static let restRadius: CGFloat = 4
    /// Shorter strokes are dots and ticks, not lines.
    public static let minimumLength: CGFloat = 12

    /// True when the stroke's samples (location and absolute time, in drawing order) end in a rest of at least
    /// `holdDuration` before the lift. The lift time is passed separately because a resting Pencil may add no samples.
    public static func isHeldLine(_ samples: [(point: CGPoint, time: TimeInterval)], liftedAt lift: TimeInterval) -> Bool {
        guard let first = samples.first, let end = samples.last,
              distance(first.point, end.point) >= minimumLength else { return false }
        let restStart = samples.reversed().prefix { distance($0.point, end.point) <= restRadius }.last?.time ?? end.time
        return lift - restStart >= holdDuration
    }

    private static func distance(_ from: CGPoint, _ end: CGPoint) -> CGFloat {
        let across = end.x - from.x, down = end.y - from.y
        return (across * across + down * down).squareRoot()
    }
}
