import NoteinoneCore
import PencilKit

extension PKDrawing {
    /// This drawing with its last stroke replaced by a straight line from the stroke's first to its last point,
    /// when that is a pen or marker stroke that ended with the Pencil held still. Nil otherwise.
    func straighteningLastStroke(liftedAt lift: Date) -> PKDrawing? {
        guard let stroke = strokes.last,
              [PKInk.InkType.pen, .monoline, .fountainPen, .marker].contains(stroke.ink.inkType) else { return nil }
        let path = stroke.path
        let started = path.creationDate.timeIntervalSinceReferenceDate
        let samples = path.map { (point: $0.location, time: started + $0.timeOffset) }
        guard StraightLineSnap.isHeldLine(samples, liftedAt: lift.timeIntervalSinceReferenceDate),
              let first = path.first, let last = path.last else { return nil }

        // Evenly spaced control points with the stroke's mid-stroke width, so the line renders at one even weight.
        let middle = path[path.count / 2]
        let steps = max(Int(hypot(last.location.x - first.location.x, last.location.y - first.location.y) / 8), 1)
        let points = (0...steps).map { step in
            let fraction = CGFloat(step) / CGFloat(steps)
            return PKStrokePoint(
                location: CGPoint(
                    x: first.location.x + (last.location.x - first.location.x) * fraction,
                    y: first.location.y + (last.location.y - first.location.y) * fraction
                ),
                timeOffset: last.timeOffset * fraction,
                size: middle.size, opacity: middle.opacity, force: middle.force,
                azimuth: middle.azimuth, altitude: middle.altitude, secondaryScale: middle.secondaryScale
            )
        }
        var straightened = self
        straightened.strokes[strokes.count - 1] = PKStroke(
            ink: stroke.ink,
            path: PKStrokePath(controlPoints: points, creationDate: path.creationDate),
            transform: stroke.transform,
            mask: stroke.mask
        )
        return straightened
    }
}
