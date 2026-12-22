import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// The one who waits for the answer together with the person, in its place on the card or in the mark. It costs nothing
/// while it is still: awake it stirs every few seconds, in one short movement; asleep, worried, on a display that is off
/// and with Reduce Motion it doesn't.
struct WaitingBuddy: View {
  let mood: NotchBuddyView.Mood
  var gaze = CGVector.zero
  let height: CGFloat
  var isOut = true
  @State private var stirs = 0
  @Environment(\.reduceMotion) private var reduceMotion
  @Dependency(\.systemClient) private var system

  var body: some View {
    let isAwake = Self.isAwake(mood, isOut: isOut, reduceMotion: reduceMotion)
    NotchBuddyView(mood: mood, gaze: reduceMotion ? .zero : gaze, height: height, isOut: isOut, stirs: stirs)
      .task(id: isAwake) {
        while isAwake, (try? await Task.sleep(for: .seconds(.random(in: 4...8)))) != nil {
          await system.displaysOn()
          stirs += 1
        }
      }
  }

  /// Whether it stirs. Otherwise there is no timer.
  static func isAwake(_ mood: NotchBuddyView.Mood, isOut: Bool, reduceMotion: Bool) -> Bool {
    mood == .waiting && isOut && !reduceMotion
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
    case .waiting, .glad: "ellipsis.bubble"
    case .worried: "exclamationmark.bubble"
    case .asleep: "moon.zzz"
    }
  }

  init?(symbol: String) {
    guard let mood = Self.allCases.first(where: { $0.symbol == symbol }) else { return nil }
    self = mood
  }
}
