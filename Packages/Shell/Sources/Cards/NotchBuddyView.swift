import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// The one who waits for the answer together with the person. It looks over an edge, which is the bottom of this view: the
/// white button's on a card, or the closed notch's. Its paws hang below that edge and its jumps go above it, so nothing
/// around may clip it.
///
/// It costs nothing while it is still. Waiting it stirs every few seconds, in one short movement; asleep, worried, on a
/// display that is off and with Reduce Motion it doesn't.
struct NotchBuddyView: View {
  enum Mood: CaseIterable, Sendable {
    case waiting, asleep, worried
  }

  /// All that can move it. However much of it changes at once, one movement plays.
  struct Cue: Equatable {
    var mood = Mood.waiting
    /// An answer has been given: it hops for joy and waits on, or goes home with joy.
    var isGlad = false
    /// Otherwise it is at home, in the notch.
    var isOut = true
    /// What it stands on: it hops over to another.
    var ground: AnyHashable = 0
    /// How long what was there before stays: a climb begins after that.
    var wait = 0.0
    /// Grows by one each time it stirs: it blinks, every third time it looks aside.
    var stirs = 0
  }

  var cue: Cue
  /// On a card it climbs on the button; otherwise it comes out of the notch.
  var isOnCard = false
  /// The way from here to the notch.
  var home = CGSize.zero
  /// Where it looks: −1…1 on both axes, y down.
  var gaze = CGVector.zero
  @State private var stirs = 0
  #if DEBUG
    @AppStorage("notchBuddy") private var chosen = "eyes"
  #endif
  @Environment(\.reduceMotion) private var reduceMotion
  @Dependency(\.systemClient) private var system

  var body: some View {
    let isAwake = Self.isAwake(cue, reduceMotion: reduceMotion)
    var cue = cue
    cue.stirs = stirs
    return figure(cue, gaze: reduceMotion ? .zero : gaze)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .task(id: isAwake) {
        while isAwake, (try? await Task.sleep(for: .seconds(.random(in: 4...8)))) != nil {
          await system.displaysOn()
          stirs += 1
        }
      }
  }

  /// The eyes. A debug build can show the other one there was, or the symbol there was before both, until one is chosen:
  /// `defaults write io.github.ortexisartem.vortex notchBuddy whirl`, or `symbol`, or `eyes`.
  @ViewBuilder private func figure(_ cue: Cue, gaze: CGVector) -> some View {
    let eyes = NotchBuddyEyes(
      cue: cue, height: Self.height(isOnCard: isOnCard), climbs: isOnCard, home: home, gaze: gaze
    )
    #if DEBUG
      switch chosen {
      case "whirl": NotchBuddyWhirl(cue: cue, height: isOnCard ? 21 : 14, climbs: isOnCard, home: home, gaze: gaze)
      case "symbol":
        if !isOnCard { Image(systemName: cue.mood.symbol).font(EarsMetrics.font).frame(maxHeight: .infinity) }
      default: eyes
      }
    #else
      eyes
    #endif
  }

  /// From the top of its open eyes to the tips of its paws.
  static func height(isOnCard: Bool) -> CGFloat { isOnCard ? 15 : 13.8 }

  /// Whether it stirs. Otherwise there is no timer.
  static func isAwake(_ cue: Cue, reduceMotion: Bool) -> Bool {
    cue.mood == .waiting && cue.isOut && !reduceMotion
  }
}

extension CGVector {
  /// Where eyes at `eyes` look to see `point`: the farther it is, the closer to 1.
  init(from eyes: CGPoint, to point: CGPoint) {
    let way = CGVector(dx: point.x - eyes.x, dy: point.y - eyes.y)
    let far = hypot(way.dx, way.dy) + 60
    self.init(dx: way.dx / far, dy: way.dy / far)
  }
}

extension NotchBuddyView.Mood {
  /// What stands for it in the mark's indicator, whose items are symbols and texts: the ears draw it instead.
  var symbol: String {
    switch self {
    case .waiting: "ellipsis.bubble"
    case .worried: "exclamationmark.bubble"
    case .asleep: "moon.zzz"
    }
  }

  init?(symbol: String) {
    guard let mood = Self.allCases.first(where: { $0.symbol == symbol }) else { return nil }
    self = mood
  }
}
