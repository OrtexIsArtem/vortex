import SwiftUI

/// Today as a snail: an Archimedean spiral of two turns, clockwise from 00:00 at the top inside, into the outer turn at
/// 12:00 without a break, to 24:00 at the top outside. Only its geometry, built once for its size: what fills it follows
/// the schedule and the clock.
struct Spiral: Sendable {
  /// The band's width, and the room between its turns.
  static let band: CGFloat = 12.5
  static let gap: CGFloat = 2.6
  /// How far out the band's middle moves in 12 hours, one turn.
  static let pitch = band + gap
  /// How far the hand reaches past the band's edges.
  static let overhang: CGFloat = 1.5

  /// The widget's, 154 pt tall.
  static let standard = Spiral(side: 154)

  /// The square the snail fills top to bottom.
  let side: CGFloat
  /// The band's middle at 00:00, which makes the snail `side` tall: 24:00's outer edge at the top, 18:00's at the bottom.
  let startRadius: CGFloat
  /// The spiral's centre in the square, where the snail's bounding box is centred in it.
  let centre: CGPoint
  /// The 48 half-hours along the band, in order, in the square.
  let pieces: [Path]

  init(side: CGFloat) {
    let start = (side - 3.5 * Self.pitch - Self.band) / 2
    let radius = { (hours: Double) in start + Self.pitch * hours / 12 }
    let outerEdge = stride(from: 0.0, through: 24, by: 0.02).map { Self.dial(radius($0) + Self.band / 2, at: $0) }
    let (xs, ys) = (outerEdge.map(\.x), outerEdge.map(\.y))
    let centre = CGPoint(x: (side - xs.min()! - xs.max()!) / 2, y: (side - ys.min()! - ys.max()!) / 2)
    self.side = side
    startRadius = start
    self.centre = centre
    pieces = (0..<ScheduleDay.slotCount).map { slot in
      // A gap before each half-hour, a wider one before each hour's first.
      let from = Double(slot) / 2 + (slot.isMultiple(of: 2) ? 0.03 : 0.012)
      let to = Double(slot + 1) / 2 - 0.012
      let hours = (0...16).map { from + (to - from) * Double($0) / 16 }
      let edge = { (offset: CGFloat, hours: Double) in
        let point = Self.dial(radius(hours) + offset, at: hours)
        return CGPoint(x: centre.x + point.x, y: centre.y + point.y)
      }
      var path = Path()
      path.addLines(hours.map { edge(Self.band / 2, $0) } + hours.reversed().map { edge(-Self.band / 2, $0) })
      path.closeSubpath()
      return path
    }
  }

  /// The band's middle `hours` after midnight: a pitch further out every 12 hours.
  func radius(at hours: Double) -> CGFloat {
    startRadius + Self.pitch * hours / 12
  }

  /// The hand at `hours`: across the band where the turn that holds that time crosses the dial, the inner turn before
  /// 12:00 and the outer from then, reaching past its edges.
  func hand(at hours: Double) -> (inner: CGPoint, outer: CGPoint) {
    let radius = radius(at: hours)
    return (point(radius - Self.band / 2 - Self.overhang, at: hours), point(radius + Self.band / 2 + Self.overhang, at: hours))
  }

  /// The middle of the hole, where it's widest: a quarter of a pitch left of the spiral's centre and below it.
  var hole: CGPoint {
    CGPoint(x: centre.x - Self.pitch / 4, y: centre.y + Self.pitch / 4)
  }

  /// Half-hour `slot` has passed by `hours` after midnight, and dims.
  static func hasPassed(_ slot: Int, at hours: Double) -> Bool {
    Double(slot + 1) / 2 <= hours
  }

  private func point(_ radius: CGFloat, at hours: Double) -> CGPoint {
    let point = Self.dial(radius, at: hours)
    return CGPoint(x: centre.x + point.x, y: centre.y + point.y)
  }

  /// `radius` from the spiral's centre at `hours` on the 12-hour dial, clockwise from the top.
  private static func dial(_ radius: CGFloat, at hours: Double) -> CGPoint {
    let angle = hours / 12 * 2 * .pi
    return CGPoint(x: radius * sin(angle), y: -radius * cos(angle))
  }
}
