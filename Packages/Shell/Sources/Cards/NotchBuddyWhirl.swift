import SwiftUI
import VortexCore
import VortexPlatform

/// The one who waits, as a small whirl that has stopped at the notch. The curl on its head is its sign: "?" while it waits,
/// "!" when something went wrong, a nightcap when it sleeps, a whirl when it is glad.
///
/// It is drawn in cells of whole screen pixels: on a button, in the button's own white, which it seems to grow out of. A
/// movement is a handful of drawings.
struct NotchBuddyWhirl: View {
  typealias Cue = NotchBuddyView.Cue

  let cue: Cue
  /// It is crisp at multiples of 7 pt.
  let height: CGFloat
  let climbs: Bool
  /// The way from here into the notch, where it flies when it is glad.
  let home: CGSize
  let gaze: CGVector

  /// The movement that plays, or the last one.
  @State private var film = WhirlFilm(from: .hidden, [])
  @State private var plays = 0
  @Environment(\.displayScale) private var scale
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    let still = WhirlFrame.still(cue)
    Color.clear
      .frame(width: height, height: height)
      .keyframeAnimator(initialValue: 0, trigger: plays) { [height, film, climbs, home, gaze, scale, reduceMotion] view, time in
        let frame = reduceMotion ? still : film.frame(at: time)
        view.overlay {
          WhirlDrawing(frame: frame, gaze: gaze, pixel: 1 / scale)
            .fill(climbs ? VortexColor.accent : VortexColor.notchText, style: FillStyle(antialiased: false))
            // Up first, then across, until its head is there.
            .offset(x: home.width * frame.flight * frame.flight, y: (home.height + height) * frame.flight * (2 - frame.flight))
        }
      } keyframes: { [film] _ in
        KeyframeTrack {
          MoveKeyframe(0)
          LinearKeyframe(film.length, duration: film.length)
        }
      }
      .modifier(WakingAnswer(isWhite: climbs))
      .onChange(of: cue) { old, new in play(from: old, to: new) }
      .onAppear { play(from: Cue(isOut: false), to: cue) }
  }

  private func play(from old: Cue, to new: Cue) {
    guard let frames = WhirlFrame.movement(from: old, to: new, climbs: climbs) else { return }
    film = WhirlFilm(from: film.last, frames)
    plays += 1
  }
}

/// Drawings one after another: each slides to its height, and stays for its time.
struct WhirlFilm {
  let first: WhirlFrame
  let frames: [WhirlFrame]

  init(from first: WhirlFrame, _ frames: [WhirlFrame]) {
    self.first = first
    self.frames = frames
  }

  var last: WhirlFrame { frames.last ?? first }
  var length: Double { frames.reduce(0) { $0 + $1.time } }

  func frame(at time: Double) -> WhirlFrame {
    guard time < length else { return last }
    var (left, last) = (time, first)
    for var frame in frames {
      guard left < frame.time else {
        (left, last) = (left - frame.time, frame)
        continue
      }
      let part = frame.curve.value(at: max(left, 0) / frame.time)
      frame.y = last.y + (frame.y - last.y) * part
      frame.flight = last.flight + (frame.flight - last.flight) * part
      return frame
    }
    return last
  }
}

/// A drawing: a body, a curl and two eyes.
struct WhirlFrame {
  var time = 0.0
  /// The cells from the edge up to its lowest row.
  var y = -1.0
  var body = Body.rest, curl = Curl.hook
  /// How far the curl's tip leans to a side, and whether it is a cell longer or shorter: it lags behind the body.
  var bend = 0, spring = 0
  var eyes = Eye.open
  /// If it isn't as the left one.
  var rightEye: Eye?
  /// The cells its face is turned by. At 5 one eye is out of sight, at 12 it shows its back.
  var turn = 0
  /// The part of the way into the notch.
  var flight = 0.0
  var curve = UnitCurve.easeOut
}

extension WhirlFrame {
  static let hidden = WhirlFrame(y: -15)

  /// The still picture: of its mood, and glad as it goes home with an answer.
  static func still(_ cue: NotchBuddyView.Cue) -> WhirlFrame {
    if cue.isGlad, !cue.isOut { return WhirlFrame(curl: .whirl, eyes: .glad) }
    return switch cue.mood {
    case .waiting: WhirlFrame()
    case .asleep: WhirlFrame(body: .low, curl: .cap, eyes: .shut)
    case .worried: WhirlFrame(body: .tight, curl: .bang, eyes: .worried)
    }
  }

  /// What plays as one cue follows another; nil: nothing.
  static func movement(from old: NotchBuddyView.Cue, to new: NotchBuddyView.Cue, climbs: Bool) -> [WhirlFrame]? {
    let still = still(new)
    switch (old.isOut, new.isOut) {
    case (false, false): return nil
    case (false, true): return (climbs ? [WhirlFrame(time: new.wait, y: -15)] + climb : peek) + [still]
    case (true, false): return new.isGlad ? joy.prefix(5) + away : duck
    // An answer and the next request may come one after the other.
    case (true, true) where new.isGlad && (!old.isGlad || new.ground != old.ground): return joy + [still]
    case (true, true) where new.mood != old.mood:
      return switch new.mood {
      case .waiting: (old.mood == .asleep ? wake : []) + [still]
      case .asleep: doze + [still]
      case .worried: fright + [still]
      }
    case (true, true) where new.ground != old.ground: return step + [still]
    case (true, true) where new.stirs != old.stirs:
      return (new.stirs.isMultiple(of: 3) ? glance(new.stirs.isMultiple(of: 2) ? 1 : -1) : blink(still)) + [still]
    case (true, true): return nil
    }
  }

  /// The curl looks round first, then the eyes. Before that a card has to be back in the notch: it rises over its edge.
  static let peek = [
    WhirlFrame(time: 0.32, y: -15), WhirlFrame(time: 0.11, y: -10, bend: 1),
    WhirlFrame(time: 0.09, y: -10, bend: -1), WhirlFrame(time: 0.10, y: -4),
    WhirlFrame(time: 0.09, y: 0, spring: 1), WhirlFrame(time: 0.06, spring: -1),
  ]
  static let climb = [
    WhirlFrame(time: CardMotion.climbDelay, y: -15), WhirlFrame(time: 0.09, y: -10, bend: 1),
    WhirlFrame(time: 0.07, y: -10, bend: -1), WhirlFrame(time: 0.08, y: -4, turn: -1), WhirlFrame(time: 0.09, y: -4, turn: 1),
    WhirlFrame(time: 0.09, y: 3, body: .tall, bend: 1, spring: -1), WhirlFrame(time: 0.06, spring: 1, curve: .easeIn),
    WhirlFrame(time: 0.07, body: .flat, spring: -1), WhirlFrame(time: 0.05, spring: 1),
  ]
  static let step = [
    WhirlFrame(time: 0.05, body: .flat, spring: -1), WhirlFrame(time: 0.09, y: 4, body: .tall, bend: 1, spring: -1),
    WhirlFrame(time: 0.08, spring: 1, curve: .easeIn), WhirlFrame(time: 0.07, body: .flat, spring: -1),
    WhirlFrame(time: 0.05, spring: 1),
  ]
  static let duck = [
    WhirlFrame(time: 0.05, body: .flat, spring: -1, eyes: .line),
    WhirlFrame(time: 0.11, y: -15, spring: 1, eyes: .line, curve: .easeIn), hidden,
  ]
  /// It nods off, catches itself, and nods off for good.
  static let doze = [
    WhirlFrame(time: 0.16, eyes: .half), WhirlFrame(time: 0.11, y: -2, bend: 1, spring: -1, eyes: .shut, curve: .easeIn),
    WhirlFrame(time: 0.13, eyes: .half), WhirlFrame(time: 0.09, y: -2, bend: 2, spring: -1, eyes: .shut, curve: .easeIn),
    WhirlFrame(time: 0.07, y: -2, body: .low, curl: .cap, eyes: .shut),
  ]
  /// One eye first.
  static let wake = [
    WhirlFrame(time: 0.14, body: .low, curl: .cap, eyes: .half, rightEye: .shut),
    WhirlFrame(time: 0.07, y: 0, body: .tall, bend: 1, spring: -1), WhirlFrame(time: 0.07, bend: -1, spring: 1),
    WhirlFrame(time: 0.05, bend: 1),
  ]
  /// It jumps, and shivers as it lands.
  static let fright = [
    WhirlFrame(time: 0.06, body: .flat, spring: -1, eyes: .flinch), WhirlFrame(time: 0.08, y: 4, body: .tight, curl: .bang),
  ] + zip([0.06, 0.04, 0.04, 0.04], [0, 1, -1, 1]).map { time, side in
    WhirlFrame(time: time, body: .tight, curl: .bang, bend: side, eyes: .flinch, turn: -side, curve: .easeIn)
  }
  /// A hop with a turn.
  static let joy = [
    WhirlFrame(time: 0.07, body: .flat, spring: -1, eyes: .glad),
    WhirlFrame(time: 0.06, y: 4, body: .tall, bend: 1, spring: -1, eyes: .glad),
    WhirlFrame(time: 0.04, y: 6, curl: .whirl, eyes: .glad, turn: 5), WhirlFrame(time: 0.05, y: 7, curl: .whirl, turn: 12),
    WhirlFrame(time: 0.04, y: 6, curl: .whirl, eyes: .glad, turn: -5),
    WhirlFrame(time: 0.07, curl: .whirl, spring: 1, eyes: .glad, curve: .easeIn),
    WhirlFrame(time: 0.07, body: .flat, curl: .whirl, spring: -1, eyes: .glad), WhirlFrame(time: 0.2, curl: .whirl, eyes: .glad),
  ]
  /// One more turn, on the way into the notch.
  static let away = zip([0, 5, 12, -5, 0], [0.15, 0.35, 0.6, 0.8, 1]).map { turn, flight in
    WhirlFrame(time: 0.04, y: 6, body: .tall, curl: .whirl, eyes: .glad, turn: turn, flight: flight, curve: .linear)
  } + [.hidden]
  static func glance(_ side: Int) -> [WhirlFrame] {
    [WhirlFrame(time: 0.04, eyes: .half), WhirlFrame(time: 0.07, bend: -side, turn: 2 * side),
     WhirlFrame(time: 0.36, turn: 2 * side), WhirlFrame(time: 0.04, eyes: .half)]
  }
  static func blink(_ open: WhirlFrame) -> [WhirlFrame] {
    var half = open, line = open
    (half.eyes, half.time, line.eyes, line.time) = (.half, 0.04, .line, 0.07)
    return [half, line, half]
  }

  /// The first and the last cell of each row from the top, 0 is the middle. Then the eyes: their first cells, their row,
  /// and how many cells they follow the pointer: on a narrow face, two would bring them together.
  struct Body {
    let rows: [ClosedRange<Int>]
    var left = -5, right = 2, eyes = 2, reach = 2.0
    static let rest = Body(rows: [-2...5, -4...5, -5...6, -6...6, -6...6, -6...6, -6...6, -6...6, -5...5])
    static let flat = Body(rows: [-2...6, -5...6, -6...7, -7...7, -7...7, -7...7, -6...6], left: -6, right: 3, eyes: 1)
    static let tall = Body(
      rows: [-1...4, -3...5, -4...5, -5...5, -5...5, -5...5, -5...5, -5...5, -5...5, -5...5, -4...4],
      left: -4, right: 1, eyes: 3, reach: 1
    )
    static let tight = Body(rows: [-2...3, -4...5, -5...6, -5...6, -5...6, -5...6, -5...6, -5...6, -4...5], left: -4)
    static let low = Body(
      rows: [-1...4, -4...5, -6...5, -7...5, -7...5, -7...5, -7...5, -6...5],
      left: -6, right: 0, reach: 1
    )
  }

  /// "#" is a cell, "x" a hole. `x` is the first column, `beside` how many rows lie beside the body, not above it.
  struct Curl {
    let rows: [String], x: Int
    var beside = 0
    static let hook = Curl(rows: [".####..", "##..##.", "##...##", ".....##", "....###"], x: -1)
    static let whirl = Curl(rows: [".#####..", "##...##.", "#..#..##", "####..##", ".....###"], x: -2)
    static let bang = Curl(rows: ["##", "##", "##", "##", "##", ".."], x: 0)
    static let cap = Curl(rows: ["x#..", "x##.", "x##.", "..##", "..##"], x: 5, beside: 7)
  }

  /// The left eye's holes, the right one mirrors them; an "o" may be the glint. An eye that follows looks at the pointer.
  struct Eye {
    let rows: [String]
    var follows = false
    static let open = Eye(rows: [".xx.", "xoox", "xoox", ".xx."], follows: true)
    static let half = Eye(rows: ["xxxx", ".xx."], follows: true)
    static let line = Eye(rows: ["xxxx", "...."], follows: true)
    static let shut = Eye(rows: ["x..x", ".xx."])
    static let glad = Eye(rows: [".xx.", "x..x", "...."])
    static let worried = Eye(rows: ["..x.", "xx..", "....", ".xx.", ".xx."])
    static let flinch = Eye(rows: ["xx..", "..xx", "xx..", "...."])
  }
}

/// The cells of a frame that are above the edge.
struct WhirlDrawing: Shape {
  let frame: WhirlFrame, gaze: CGVector, pixel: CGFloat

  func path(in rect: CGRect) -> Path {
    let cell = max(1, (rect.height / 14 / pixel).rounded(.down)) * pixel
    func snap(_ length: CGFloat) -> CGFloat { (length / pixel).rounded() * pixel }
    let middle = snap(rect.midX - cell / 2), bottom = rect.maxY - snap(frame.y * cell)
    return Path { path in
      for y in 0..<20 {
        let top = bottom - CGFloat(y + 1) * cell, height = min(cell, rect.maxY - top)
        for x in -9...9 where height > 0 && isFilled(frame.turn == 12 ? -x : x, y) {
          path.addRect(CGRect(x: middle + CGFloat(x) * cell, y: top, width: cell, height: height))
        }
      }
    }
  }

  /// x is counted from the middle, y from the body's lowest row.
  private func isFilled(_ x: Int, _ y: Int) -> Bool {
    let body = frame.body.rows, curl = frame.curl
    let above = y - body.count + curl.beside, height = above > 0 ? max(1, above - frame.spring) : above
    let lean = (Double(frame.bend * height) / Double(curl.rows.count - 1)).rounded()
    let mark = curl.rows.mark(x - curl.x - Int(lean), height)
    guard mark == ".", y < body.count else { return mark == "#" }
    let row = body[body.count - 1 - y], isInside = row.lowerBound < x && x < row.upperBound
    return row.contains(x) && !(isInside && (isEye(x, y, isLeft: true) || isEye(x, y, isLeft: false)))
  }

  private func isEye(_ x: Int, _ y: Int, isLeft: Bool) -> Bool {
    let eye = isLeft ? frame.eyes : frame.rightEye ?? frame.eyes, isFollowing = eye.follows && frame.turn == 0
    let look = isFollowing ? Int((gaze.dx * frame.body.reach).rounded()) : frame.turn
    let up = isFollowing ? -Int(gaze.dy.rounded()) : 0
    // On a turned face the far eye moves less, and narrows.
    let shift = abs(look) > 2 ? look : isLeft ? max(-1, look) : min(1, look)
    let column = x - shift - (isLeft ? frame.body.left : frame.body.right), row = y - up - frame.body.eyes
    let mark = eye.rows.mark(isLeft ? column : 3 - column, row)
    return mark == "x" || mark == "o" && (column, row) != (look < 0 ? 2 : 1, up < 0 ? 1 : 2)
  }
}

extension [String] {
  /// The mark at a column of a row, the rows counted from the last one.
  fileprivate func mark(_ column: Int, _ row: Int) -> Character {
    guard indices.contains(row), column >= 0 else { return "." }
    return self[count - 1 - row].dropFirst(column).first ?? "."
  }
}
