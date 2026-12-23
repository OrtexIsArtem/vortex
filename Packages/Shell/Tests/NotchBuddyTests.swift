import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// The one who waits for the answer together with the person: when it stirs, where it looks, how it moves. Its pictures are
/// for the eye.
@MainActor
struct NotchBuddyTests {
  typealias Cue = NotchBuddyView.Cue
  typealias Mood = NotchBuddyView.Mood

  /// Asleep, worried, at home and with Reduce Motion it is still: no timer runs for it.
  @Test
  func itStirsOnlyWhileItWaits() {
    #expect(NotchBuddyView.isAwake(Cue(), reduceMotion: false))
    #expect(!NotchBuddyView.isAwake(Cue(isOut: false), reduceMotion: false))
    #expect(!NotchBuddyView.isAwake(Cue(), reduceMotion: true))
    for mood in [Mood.asleep, .worried] {
      #expect(!NotchBuddyView.isAwake(Cue(mood: mood), reduceMotion: false))
    }
  }

  /// The ears draw it in place of the mark's symbol.
  @Test
  func theMarksSymbolTellsItsMood() {
    for mood in Mood.allCases {
      #expect(Mood(symbol: mood.symbol) == mood)
    }
    #expect(Mood(symbol: "timer") == nil)
  }

  @Test
  func itLooksAtThePointer() {
    let eyes = CGPoint(x: 380, y: 80)
    #expect(CGVector(from: eyes, to: eyes) == .zero)
    let left = CGVector(from: eyes, to: CGPoint(x: 20, y: 80))
    #expect(left.dx < -0.8 && left.dx > -1 && left.dy == 0)
    let near = CGVector(from: eyes, to: CGPoint(x: 380, y: 90))
    #expect(near.dx == 0 && near.dy > 0 && near.dy < 0.2)
  }

  /// The panel tells where the pointer is with its shoulders and the notch, the card's views think without them.
  @Test
  func thePointerIsTakenFromTheContentsCorner() {
    let card = NotchCard(id: "a", sender: "Claude", title: "Push?", buttons: [.init(id: "yes", title: "Yes", kind: .main)])
    let place = CardPlace.notch(CGRect(x: 0, y: 0, width: 185, height: 32), earWidth: 0)
    let content = CardContent.card(CardPage(id: .init(feature: "claude", card: "a"), card: card))
    let model = CardPanelModel(content: content, place: place)
    model.movePointer(to: CGPoint(x: 10, y: 32), in: 460)
    #expect(model.pointer == .zero)
    model.movePointer(to: nil, in: 460)
    #expect(model.pointer == nil)
  }

  // MARK: How it moves

  /// However much changes at once, one movement plays: of an answer with the next request behind it, the joy.
  @Test
  func oneMovementPlaysForAChange() {
    func movement(_ old: Cue, _ new: Cue, climbs: Bool = true) -> EyesMovement? { EyesMovement(from: old, to: new, climbs: climbs) }
    let answered = Cue(isGlad: true, ground: "b")
    #expect(movement(Cue(isOut: false), Cue()) == .climb)
    #expect(movement(Cue(isOut: false), Cue(), climbs: false) == .peek)
    #expect(movement(Cue(ground: "a"), Cue(ground: "b")) == .step)
    #expect(movement(Cue(ground: "a"), answered) == .hop)
    #expect(movement(Cue(isGlad: true, ground: "a"), answered) == .hop)
    #expect(movement(answered, answered) == nil && movement(answered, Cue(ground: "c")) == .step)
    #expect(movement(Cue(), Cue(isGlad: true, isOut: false)) == .leave)
    #expect(movement(Cue(), Cue(mood: .asleep)) == .doze && movement(Cue(mood: .asleep), Cue()) == .wake)
    #expect(movement(Cue(), Cue(mood: .worried)) == .fret && movement(Cue(mood: .worried), Cue()) == .blink)
    #expect(movement(Cue(stirs: 1), Cue(stirs: 2)) == .blink && movement(Cue(stirs: 2), Cue(stirs: 3)) == .glance)
    #expect(movement(Cue(isOut: false), Cue(isOut: false, stirs: 1)) == nil)
  }

  /// The button of a request that follows an answer waits until that has gone, and so does the climb: its paws are black
  /// and show on whatever is still there.
  @Test
  func theClimbWaitsForItsButton() {
    func start(_ cue: Cue) -> Double? { EyesMovement.climb.poses(for: cue).first?.seconds }
    #expect(start(Cue()) == CardMotion.climbDelay)
    #expect(start(Cue(wait: CardMotion.hold)) == CardMotion.climbDelay + CardMotion.hold)
  }

  /// Once a movement is over, it is the still picture of its mood, or at home.
  @Test(arguments: EyesMovement.allCases, Mood.allCases)
  func everyMovementEndsInAStillPicture(movement: EyesMovement, mood: Mood) {
    let cue = Cue(mood: mood)
    #expect(movement.poses(for: cue).last?.pose == (movement == .leave ? .gone : EyesPose(cue)))
  }

  /// The ears' panel has room for its paws, however it moves in the notch, and the card between the button and the arrows
  /// for its jumps.
  @Test(arguments: EyesMovement.allCases, Mood.allCases)
  func thereIsRoomForItsMovements(movement: EyesMovement, mood: Mood) {
    let cue = Cue(mood: mood)
    let timeline = KeyframeTimeline(initialValue: EyesPose(cue)) { movement.keyframes(for: cue) }
    for pose in stride(from: 0, through: timeline.duration, by: 1.0 / 120).map(timeline.value(time:)) where movement != .leave {
      if ![.climb, .step, .hop].contains(movement) {
        #expect(EyesPicture.paws(max(pose.left, pose.right)) * NotchBuddyView.height(isOnCard: false) / 22 <= EarsMetrics.paws)
      }
      if movement != .peek {
        #expect((pose.lift + 8 * pose.stretch) * NotchBuddyView.height(isOnCard: true) / 22 <= 37)
      }
    }
  }
}
