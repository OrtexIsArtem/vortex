import SwiftUI
import VortexCore
import VortexPlatform

extension CardStage {
  /// How the one who waits closes a card that nobody has touched, once the rules say so (`isClosing`): it pulls at the lower
  /// edge twice, with a look at the reader after each, and goes up into the notch with the card at the third pull. With
  /// Reduce Motion it stays on its button, and only the words get dimmer at each pull.
  enum Closing: Equatable {
    /// From its button to the edge.
    case comes
    case pulls
    /// The person has stopped it: it lets go, and is soon back on its button.
    case caught
    /// The card goes, and it goes along.
    case folds
  }
}

extension CardMotion {
  /// So long it is on its way to the edge.
  static let arrival = 0.88
  /// And so long all of it takes, until the third pull folds the card.
  static let closing = arrival + 2.99
  /// It stands caught for so long.
  static let caught = 0.79
  /// The edge once that is free again.
  private static let letGo = Spring(response: 0.25, dampingRatio: 0.3)

  /// How far up the edge is where it is held, in points; below 0 as it gives way first, or springs back.
  @KeyframeTrackContentBuilder<CGFloat>
  static func pull(_ isOn: Bool) -> some KeyframeTrackContent<CGFloat> {
    if isOn {
      LinearKeyframe(-0.9, duration: 0.08, timingCurve: .easeOut)
      LinearKeyframe(4, duration: 0.2, timingCurve: .easeOut)
      LinearKeyframe(4.4, duration: 0.18, timingCurve: .easeInOut)
      SpringKeyframe(0, duration: 0.94, spring: letGo)
      LinearKeyframe(-1.5, duration: 0.1, timingCurve: .easeOut)
      LinearKeyframe(7.4, duration: 0.24, timingCurve: .easeOut)
      LinearKeyframe(8, duration: 0.26, timingCurve: .easeInOut)
      SpringKeyframe(0, duration: 0.85, spring: letGo)
      LinearKeyframe(-2.8, duration: 0.14, timingCurve: .easeOut)
      // The card folds from here on, and is home by the end.
      LinearKeyframe(16, duration: 0.12, timingCurve: .easeIn)
      LinearKeyframe(0, duration: 0.16, timingCurve: .easeInOut)
    } else {
      SpringKeyframe(0, duration: 1, spring: letGo)
    }
  }

  /// Where on a card so wide it takes hold of the edge: under a bar of the limits, so it covers no letter of theirs, or
  /// anywhere if there are none.
  static func grip(under bars: [CGRect], width: CGFloat) -> CGFloat {
    let wished = width * 0.65
    // Its half is 10 pt wide.
    let places = bars.map { min(max(wished, $0.minX + 10), $0.maxX - 10) }
    return places.min { abs($0 - wished) < abs($1 - wished) } ?? wished
  }
}

/// The bars of the limits, in the card's own coordinates.
struct LimitBars: PreferenceKey {
  static let defaultValue: [CGRect] = []
  static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}

/// What a pull at its lower edge does to a card: each time it looks as if the card began to fold.
struct CardPull: Equatable {
  /// How far up the edge is where it is held.
  var lift: CGFloat = 0
  /// How much dimmer the words are.
  var dim = 0.0
  /// How far each side draws in.
  var draw: CGFloat { 5 * min(max(lift / 8, -0.4), 1.15) }
}

extension EnvironmentValues {
  @Entry var cardPull = CardPull()
}

extension View {
  /// All of the card gives as it is pulled at.
  func pulled(_ closing: CardStage.Closing?) -> some View { modifier(Pulled(isOn: closing == .pulls || closing == .folds)) }
}

/// A line from side to side, as long as the card is wide then.
struct PulledHairline: View {
  @Environment(\.cardPull) private var pull

  var body: some View {
    Hairline().padding(.horizontal, max(pull.draw, 0))
  }
}

private struct Pulled: ViewModifier {
  let isOn: Bool
  @Environment(\.reduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content.keyframeAnimator(initialValue: CGFloat.zero, trigger: isOn) { [reduceMotion] card, lift in
      card.environment(\.cardPull, CardPull(lift: reduceMotion ? 0 : lift, dim: 0.2 * min(max(lift / 8, 0), 1)))
    } keyframes: { [isOn] _ in
      CardMotion.pull(isOn)
    }
  }
}

/// The one who waits at the card's lower edge.
struct CardCloser: View {
  /// Until it is out of sight behind its button.
  static let wait = 0.3
  let stage: CardStage
  @Environment(\.cardPull) private var pull

  var body: some View {
    // Up with the edge.
    let way = stage.isOut
      ? .zero : CGSize(width: CardOutline.home(of: stage.grip, stage.bud), height: stage.bud.height - stage.size.height)
    NotchBuddyEyes(
      cue: .init(isOut: stage.closing != nil, closing: stage.closing, wait: Self.wait),
      height: NotchBuddyView.height(isOnCard: true), climbs: true, home: .zero, gaze: .zero
    )
    .frame(width: 0, height: 0, alignment: .bottom)
    .offset(x: stage.grip + way.width, y: way.height - pull.lift)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
