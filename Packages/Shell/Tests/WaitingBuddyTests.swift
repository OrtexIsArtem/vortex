import CoreGraphics
import Testing
import VortexCore

@testable import VortexShell

/// The one who waits for the answer together with the person: when it stirs, where it looks, what the mark says of it.
@MainActor
struct WaitingBuddyTests {
  /// Asleep, worried or glad, behind its edge and with Reduce Motion it is still: no timer runs for it.
  @Test
  func itStirsOnlyWhileItWaits() {
    #expect(WaitingBuddy.isAwake(.waiting, isOut: true, reduceMotion: false))
    #expect(!WaitingBuddy.isAwake(.waiting, isOut: false, reduceMotion: false))
    #expect(!WaitingBuddy.isAwake(.waiting, isOut: true, reduceMotion: true))
    for mood in [NotchBuddyView.Mood.asleep, .worried, .glad] {
      #expect(!WaitingBuddy.isAwake(mood, isOut: true, reduceMotion: false))
    }
  }

  /// The ears draw it in place of the mark's symbol.
  @Test
  func theMarksSymbolTellsItsMood() {
    for mood in [NotchBuddyView.Mood.waiting, .asleep, .worried] {
      #expect(NotchBuddyView.Mood(symbol: mood.symbol) == mood)
    }
    #expect(NotchBuddyView.Mood(symbol: "timer") == nil)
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
}
