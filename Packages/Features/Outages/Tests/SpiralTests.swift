import Foundation
import Testing

@testable import FeatureOutages

/// The snail's geometry: two turns, the hand on the turn that holds now, the snail in its square, the halves passed.
struct SpiralTests {
  let spiral = Spiral.standard

  @Test
  func radiusRisesByAPitchEachTurn() {
    #expect(abs(spiral.radius(at: 12) - spiral.radius(at: 0) - Spiral.pitch) < 1e-9)
    #expect(abs(spiral.radius(at: 24) - spiral.radius(at: 12) - Spiral.pitch) < 1e-9)
    #expect(abs(spiral.radius(at: 18) - spiral.radius(at: 6) - Spiral.pitch) < 1e-9)
    #expect(Spiral.pitch == Spiral.band + Spiral.gap)
  }

  /// A time's line from the centre crosses both turns: at 11:50 the inner one holds now, at 12:10 the outer, a pitch out
  /// from where 00:10 crossed.
  @Test
  func handCrossesTheTurnThatHoldsNow() {
    let beforeNoon = 11 + 50 / 60.0
    let afterNoon = 12 + 10 / 60.0
    #expect(abs(middle(of: spiral.hand(at: beforeNoon)) - spiral.radius(at: beforeNoon)) < 1e-9)
    #expect(abs(middle(of: spiral.hand(at: afterNoon)) - spiral.radius(at: afterNoon - 12) - Spiral.pitch) < 1e-9)
    // Across the band, past its edges.
    let ends = spiral.hand(at: afterNoon)
    #expect(abs(distance(ends.outer) - distance(ends.inner) - Spiral.band - 2 * Spiral.overhang) < 1e-9)
    // 11:50 and 23:50 cross the same line, a turn apart.
    #expect(abs(middle(of: spiral.hand(at: beforeNoon + 12)) - middle(of: spiral.hand(at: beforeNoon)) - Spiral.pitch) < 1e-9)
  }

  @Test
  func snailFillsItsSquare() {
    #expect(spiral.pieces.count == 48)
    let box = spiral.pieces.reduce(CGRect.null) { $0.union($1.boundingRect) }
    #expect(box.minY >= -0.1 && box.maxY <= 154.1)
    #expect(box.height > 153.5)
    #expect(box.width < 154)
    #expect(abs(box.midX - 77) < 0.5)
  }

  @Test
  func halvesPassAsTheyEnd() {
    // 15:31: 15:00–15:30 has passed, 15:30–16:00 hasn't.
    let afternoon = 15 + 31 / 60.0
    #expect(Spiral.hasPassed(30, at: afternoon))
    #expect(!Spiral.hasPassed(31, at: afternoon))
    #expect((0..<48).filter { Spiral.hasPassed($0, at: afternoon) }.count == 31)
    // At noon the morning has passed, and none of the afternoon.
    #expect(Spiral.hasPassed(23, at: 12) && !Spiral.hasPassed(24, at: 12))
    #expect(!Spiral.hasPassed(0, at: 0))
  }

  /// How far the middle of the hand is from the spiral's centre.
  func middle(of hand: (inner: CGPoint, outer: CGPoint)) -> CGFloat {
    distance(CGPoint(x: (hand.inner.x + hand.outer.x) / 2, y: (hand.inner.y + hand.outer.y) / 2))
  }

  func distance(_ point: CGPoint) -> CGFloat {
    hypot(point.x - spiral.centre.x, point.y - spiral.centre.y)
  }
}
