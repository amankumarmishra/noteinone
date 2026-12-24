import Foundation
import Testing
@testable import NoteinoneCore

struct StraightLineSnapTests {
    private typealias Sample = (point: CGPoint, time: TimeInterval)

    private func sample(_ x: Double, _ y: Double, at time: TimeInterval) -> Sample {
        (CGPoint(x: x, y: y), time)
    }

    /// A stroke from (0, 0) to (100, 0) drawn in 0.2 s, one sample every 10 ms.
    private var line: [Sample] {
        (0...20).map { step in sample(Double(step * 5), 0, at: Double(step) / 100) }
    }

    @Test func quickLineIsLeftAlone() {
        #expect(!StraightLineSnap.isHeldLine(line, liftedAt: 0.21))
    }

    @Test func restingWithoutNewSamplesSnaps() {
        #expect(StraightLineSnap.isHeldLine(line, liftedAt: 0.75))
    }

    @Test func jitterWhileRestingStillCountsAsHolding() {
        let rest: [Sample] = (1...30).map { step in
            let time: TimeInterval = 0.2 + Double(step) / 50
            return sample(Double(100 + step % 3), Double(step % 2), at: time)
        }
        #expect(StraightLineSnap.isHeldLine(line + rest, liftedAt: 0.8))
    }

    @Test func movingAtTheEndIsNotHolding() {
        let drift: [Sample] = (1...30).map { step in
            let time: TimeInterval = 0.2 + Double(step) / 50
            return sample(Double(100 + step * 2), 0, at: time)
        }
        #expect(!StraightLineSnap.isHeldLine(line + drift, liftedAt: 0.8))
    }

    @Test func heldDotIsNotALine() {
        #expect(!StraightLineSnap.isHeldLine([sample(10, 10, at: 0), sample(13, 12, at: 0.1)], liftedAt: 1))
        #expect(!StraightLineSnap.isHeldLine([], liftedAt: 1))
    }
}
