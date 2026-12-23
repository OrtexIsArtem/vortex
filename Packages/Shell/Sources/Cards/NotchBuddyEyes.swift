import SwiftUI
import VortexCore
import VortexPlatform

/// The one who waits, as the dark of the notch itself: four ovals. It is as black as the notch, so all there is to see of
/// it are its eyes in the dark and its paws over the bright edge it looks from: the white button's, or the screen's right
/// under the notch.
struct NotchBuddyEyes: View {
  typealias Cue = NotchBuddyView.Cue

  let cue: Cue
  /// From the top of its open eyes to the tips of its paws.
  let height: CGFloat
  /// It comes from behind the edge, paws first, as onto a button.
  let climbs: Bool
  /// The way from here to the notch: it comes from there and goes back there.
  let home: CGSize
  let gaze: CGVector

  @State private var movement = EyesMovement.peek
  /// Where the movement begins; one that interrupts another goes on from where it is.
  @State private var start = EyesPose.gone
  @State private var plays = 0
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    let look = cue.mood == .asleep ? .zero : CGSize(width: gaze.dx, height: gaze.dy)
    let still = EyesPose(cue)
    Color.clear
      .keyframeAnimator(initialValue: start, trigger: plays) { [reduceMotion, height, home] view, pose in
        view.overlay(alignment: .bottom) {
          EyesPicture(pose: reduceMotion ? still : pose, height: height, home: home, gaze: look)
        }
      } keyframes: { [movement, cue] _ in
        movement.keyframes(for: cue)
      }
      .animation(.spring(duration: 0.28, bounce: 0.3), value: look)
      .onChange(of: cue) { old, new in play(from: old, to: new) }
      .onAppear { play(from: Cue(isOut: false), to: cue) }
  }

  private func play(from old: Cue, to new: Cue) {
    guard let next = EyesMovement(from: old, to: new, climbs: climbs) else { return }
    movement = next
    start = next == .climb ? .behind : old.isOut ? EyesPose(old) : .gone
    plays += 1
  }
}

/// How it holds itself. A still picture is one pose, a movement a few of them. Sizes are for a height of 22.
@Animatable
struct EyesPose: Equatable {
  /// How far the eyes are shut, and the right one alone.
  var shut: CGFloat = 0
  var wink: CGFloat = 0
  /// Which way the shut eyes bend: 0 down, asleep; 1 up, glad.
  var smile: CGFloat = 0
  /// The eyes get smaller and the brows come out of them.
  var worry: CGFloat = 0
  /// The middle of the eyes above the edge.
  var lift: CGFloat = 10
  /// Degrees, clockwise.
  var lean: CGFloat = 0
  /// Over 1 it is taller and narrower.
  var stretch: CGFloat = 1
  /// 0 is so deep in the dark that nothing is seen.
  var near: CGFloat = 1
  /// 1 is at home, in the notch.
  var away: CGFloat = 0
  /// How far each paw reaches over the edge.
  var left: CGFloat = 1
  var right: CGFloat = 1
  /// A look aside of its own, on top of the gaze.
  var glance: CGFloat = 0
}

extension EyesPose {
  /// Deep in the dark and almost a turn away, so it comes and goes along the curl of Vortex's sign.
  static let gone = EyesPose(shut: 0.6, lift: 14, lean: -300, near: 0, away: 1, left: 0, right: 0)
  /// Under the edge, where a climb begins.
  static let behind = EyesPose(lift: -8, left: 0, right: 0)

  /// The still picture: of its mood, and glad as it goes home with an answer.
  init(_ cue: NotchBuddyView.Cue) {
    switch cue.mood {
    case .waiting: self.init()
    case .asleep: self.init(shut: 1, lift: 6.6, lean: 9, right: 1.3)
    case .worried: self.init(worry: 1, lift: 7.5, left: 0.85, right: 0.85)
    }
    if cue.isGlad, !cue.isOut { smiles() }
  }

  fileprivate mutating func smiles() { (shut, smile, worry) = (1, 1, 0) }

  fileprivate func with(_ change: (inout EyesPose) -> Void) -> EyesPose {
    var pose = self
    change(&pose)
    return pose
  }
}

enum EyesMovement: CaseIterable {
  case peek, climb, step, blink, glance, doze, wake, fret, hop, leave

  /// What plays as one cue follows another; nil: nothing.
  init?(from old: NotchBuddyView.Cue, to new: NotchBuddyView.Cue, climbs: Bool) {
    switch (old.isOut, new.isOut) {
    case (false, false): return nil
    case (false, true): self = climbs ? .climb : .peek
    case (true, false): self = .leave
    // An answer and the next request may come one after the other.
    case (true, true) where new.isGlad && (!old.isGlad || new.ground != old.ground): self = .hop
    case (true, true) where new.mood != old.mood:
      self = switch new.mood {
      // Another face changes behind a blink.
      case .waiting: old.mood == .asleep ? .wake : .blink
      case .asleep: .doze
      case .worried: .fret
      }
    case (true, true) where new.ground != old.ground: self = .step
    case (true, true) where new.stirs != old.stirs: self = new.stirs.isMultiple(of: 3) ? .glance : .blink
    case (true, true): return nil
    }
  }

  /// All but `leave` end in the still picture.
  func poses(for cue: NotchBuddyView.Cue) -> [(seconds: Double, pose: EyesPose)] {
    var poses = steps.map { (seconds: $0, pose: EyesPose(cue).with($1)) }
    if self == .climb { poses[0].seconds += cue.wait }
    return poses
  }

  func keyframes(for cue: NotchBuddyView.Cue) -> some Keyframes<EyesPose> {
    KeyframeTrack {
      for (seconds, pose) in poses(for: cue) { CubicKeyframe(pose, duration: seconds) }
    }
  }

  /// The poses on the way: the seconds before each, and what it has different from the still picture.
  private var steps: [(Double, (inout EyesPose) -> Void)] {
    switch self {
    // Low along the edge, as a number may stand on its way, and up to look.
    case .peek: [
        (CardMotion.peekDelay, { $0 = .gone }),
        (0.12, { $0.shut = 0.5; $0.near = 0.5; $0.away = 0.25; $0.lift = 4.4; $0.lean = -30; $0.left = 0; $0.right = 0 }),
        (0.08, { $0.near = 0.6; $0.away = 0.05; $0.lift = 5; $0.left = 0; $0.right = 0 }),
        (0.09, { $0.near = 1.05; $0.lift += 0.8; $0.left = 0; $0.right = 0 }),
        (0.06, { $0.lift -= 0.6; $0.left = 1.25; $0.right = 0 }), (0.06, { $0.lift -= 0.4; $0.right = 1.25 }), (0.10, { _ in }),
      ]
    // It waits for its button first.
    case .climb: [
        (CardMotion.climbDelay, { $0 = .behind }),
        (0.05, { $0.lift = -8; $0.left = 1.3; $0.right = 0 }), (0.05, { $0.lift = -8; $0.right = 1.3 }),
        (0.06, { $0.lift = -5; $0.stretch = 1.1 }), (0.12, { $0.lift += 2.2; $0.stretch = 1.1 }),
        (0.07, { $0.lift -= 0.9; $0.stretch = 0.93 }), (0.09, { _ in }),
      ]
    case .step: [
        (0.06, { $0.lift -= 2.4; $0.stretch = 0.88 }), (0.11, { $0.lift += 6; $0.stretch = 1.1; $0.left = 0; $0.right = 0 }),
        (0.10, { $0.lift -= 1.4; $0.stretch = 0.92; $0.left = 1.2; $0.right = 1.2 }), (0.09, { _ in }),
      ]
    case .blink:
      [(0.05, { $0.shut = 1; $0.lift -= 0.6 }), (0.03, { $0.shut = 1; $0.lift -= 0.6 }), (0.11, { _ in })]
    case .glance: [
        (0.05, { $0.shut = 0.6; $0.glance = -0.6 }), (0.07, { $0.glance = -1 }), (0.28, { $0.glance = -1 }),
        (0.05, { $0.shut = 0.6; $0.glance = -0.4 }), (0.08, { _ in }),
      ]
    case .doze: [
        (0.16, { $0.shut = 0.55; $0.lift = 8.8; $0.lean = 0; $0.right = 1 }),
        (0.09, { $0.shut = 0.3; $0.lift = 9.5; $0.lean = 0; $0.right = 1 }),
        (0.17, { $0.lift += 0.2; $0.lean = 6; $0.right = 1 }), (0.18, { _ in }),
      ]
    case .wake: [
        (0.08, { $0.shut = 0.35; $0.wink = 1; $0.lift = 6.8; $0.lean = 7 }),
        (0.08, { $0.shut = 0.25; $0.wink = 1; $0.lift = 6.8; $0.lean = 6 }),
        (0.12, { $0.lift += 2.2; $0.lean = -2; $0.stretch = 1.1 }), (0.08, { $0.lift -= 0.7; $0.stretch = 0.96 }), (0.08, { _ in }),
      ]
    case .fret: [
        (0.07, { $0.worry = 0; $0.lift = 12.2; $0.stretch = 1.12 }), (0.09, { $0.lift -= 1; $0.stretch = 0.95 }),
        (0.05, { $0.lean = 4 }), (0.05, { $0.lean = -4 }), (0.05, { $0.lean = 2 }), (0.07, { _ in }),
      ]
    case .hop: [
        (0.09, { $0.smiles(); $0.lift = 6.8; $0.stretch = 0.84 }),
        (0.14, { $0.smiles(); $0.lift = 23; $0.stretch = 1.12; $0.left = 0; $0.right = 0 }),
        (0.12, { $0.smiles(); $0.lift = 8.2; $0.stretch = 0.88; $0.left = 1.25; $0.right = 1.25 }),
        (0.09, { $0.smiles(); $0.lift = 11 }), (0.16, { $0.smiles(); $0.lift = 10 }), (0.11, { _ in }),
      ]
    case .leave: [
        (0.08, { $0.lift = 6.8; $0.stretch = 0.84 }),
        (0.10, { $0.lift = 24; $0.lean = -20; $0.stretch = 1.25; $0.away = 0.12; $0.left = 0; $0.right = 0 }),
        (0.09, { $0.lift = 20; $0.lean = -150; $0.near = 0.75; $0.away = 0.6; $0.left = 0; $0.right = 0 }), (0.09, { $0 = .gone }),
      ]
    }
  }
}

/// The picture of a pose, with room around the edge for every movement.
@Animatable
struct EyesPicture: View {
  @AnimatableIgnored let pose: EyesPose
  @AnimatableIgnored let height: CGFloat
  @AnimatableIgnored let home: CGSize
  var gaze: CGSize

  var body: some View {
    let look = min(max(gaze.width + pose.glance, -1), 1), near = max(pose.near, 0)
    Canvas { canvas, size in
      canvas.translateBy(x: size.width / 2, y: size.height - height)
      canvas.scaleBy(x: height / 22, y: height / 22)
      for (side, reach) in [(-1.0, pose.left), (1.0, pose.right)] where reach > 0 {
        let paw = CGRect(x: side * 10.1 - 4.5, y: Self.paws(reach) - 8.8, width: 9, height: 8.8)
        canvas.fill(Path(ellipseIn: paw), with: .color(VortexColor.notch))
      }
      // The edge is in front of it, and a black rim keeps its eyes off a white button.
      canvas.clip(to: Path(CGRect(x: -100, y: -200, width: 200, height: 198.5)))
      canvas.translateBy(x: look * 2.8, y: gaze.height * 1.5 - pose.lift)
      canvas.rotate(by: .degrees(pose.lean + look * 3))
      canvas.scaleBy(x: near / pose.stretch, y: near * pose.stretch)
      for side in [-1.0, 1.0] {
        // The eye at the side it looks to is farther away. Shut they are wider.
        let far = max(0, look * side), shut = min(max(side < 0 ? pose.shut : max(pose.shut, pose.wink), 0), 1)
        var canvas = canvas
        canvas.translateBy(x: side * (6.1 + 0.7 * shut - 0.4 * abs(look)), y: 0)
        canvas.scaleBy(x: 1 - 0.16 * far, y: 1 - 0.05 * far)
        let eye = eye(side, shut: shut), ink = GraphicsContext.Shading.color(VortexColor.notchText)
        canvas.fill(eye, with: ink)
        canvas.stroke(eye, with: ink, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
      }
    }
    .frame(width: height * 4, height: height * 6)
    .offset(x: home.width * pose.away, y: home.height * pose.away + height)
  }

  /// How far below the edge a paw that reaches so far ends.
  static func paws(_ reach: CGFloat) -> CGFloat { reach * 4.6 - 0.2 }

  /// Two curves, the lids, and in worry a line above them. A round pen goes over it all, so nothing has a sharp corner.
  private func eye(_ side: CGFloat, shut: CGFloat) -> Path {
    let worry = min(max(pose.worry, 0), 1)
    let half = 3.8 + 0.8 * shut - 0.7 * worry, open = 8.2 - 2.5 * worry
    // Where the lids meet: a little down in sleep, up in a smile. Shut, they bend softer.
    let line = 2.4 - 6.9 * pose.smile, soft = half * (1 - 0.5 * shut)
    let upper = shut * (line + open) - open, lower = shut * (line - open) + open
    return Path { path in
      path.move(to: CGPoint(x: -half, y: 0))
      path.addCurve(to: CGPoint(x: half, y: 0), control1: CGPoint(x: -soft, y: upper), control2: CGPoint(x: soft, y: upper))
      path.addCurve(to: CGPoint(x: -half, y: 0), control1: CGPoint(x: soft, y: lower), control2: CGPoint(x: -soft, y: lower))
      path.closeSubpath()
      // The brow comes out of the upper lid once the eye has got smaller.
      let brow = 1.6 * worry - 0.6
      guard brow > 0 else { return }
      path.move(to: CGPoint(x: side * 4 * brow, y: -8.6 * brow))
      path.addLine(to: CGPoint(x: side * -2.4 * brow, y: -10.8 * brow))
    }
  }
}
