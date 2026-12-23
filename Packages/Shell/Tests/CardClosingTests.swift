import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// When the time of a card that nobody has touched is over, the one who waits closes it, which takes a while: a person who
/// only reads it can still hold it. How it does that is in CardMotionTests, and its films are for the eye.
@MainActor
@Suite(.timeLimit(.minutes(10)))
struct CardClosingTests {
  let cards = CardsHarness()
  nonisolated static let closing = Duration.seconds(CardMotion.closing)

  /// A second after it came it is out, and its 20 s begin.
  private func bringOut(_ requests: NotchCard...) async {
    for request in requests { await cards.ask(request) }
    await cards.pass(.seconds(1))
  }

  @Test
  func itTakesAWhileAndTheCardFolds() async {
    await bringOut(.question("push"))
    await cards.pass(.milliseconds(19_999))
    #expect(!cards.state.isClosing)
    await cards.pass(.milliseconds(1))
    #expect(cards.state.isClosing && cards.inSight == "push")
    await cards.pass(Self.closing - .milliseconds(1))
    #expect(cards.state.isClosing && cards.inSight == "push" && cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(!cards.state.isClosing && cards.inSight == nil && cards.state.mark?.count == 1)
    #expect(await cards.panel(2) == ["present", "dismiss"])
  }

  /// The pointer stops it, however far it is. From then on the person knows how to hold the card: once the pointer has left,
  /// that folds as ever.
  @Test(arguments: [Duration.zero, .seconds(2), closing - .milliseconds(1)])
  func thePointerStopsIt(after time: Duration) async {
    await bringOut(.question("push"))
    await cards.pass(.seconds(20) + time)
    #expect(cards.state.isClosing)
    await cards.pointer(isInside: true)
    #expect(!cards.state.isClosing && cards.inSight == "push")
    await cards.pass(.seconds(600))
    #expect(!cards.state.isClosing && cards.inSight == "push")
    await cards.pointer(isInside: false)
    await cards.pass(.milliseconds(2_999))
    #expect(!cards.state.isClosing && cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    #expect(!cards.state.isClosing && cards.inSight == nil)
  }

  /// The pointer has been on it before: it folds at once.
  @Test
  func aTouchedCardFoldsAtOnce() async {
    await bringOut(.question("push"))
    await cards.touch()
    await cards.pass(.milliseconds(19_999))
    #expect(!cards.state.isClosing && cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    #expect(!cards.state.isClosing && cards.inSight == nil)
  }

  /// He may tick and write without the pointer too: that is a touch as well.
  @Test(arguments: [false, true])
  func whatHeDoesOnTheCardIsATouch(writes: Bool) async {
    await bringOut(writes ? .words("push") : .several("sounds"))
    await cards.pass(.seconds(1))
    await cards.press(writes ? "write" : "1")
    await cards.send(.writingEnded)
    await cards.pass(.seconds(20))
    #expect(!cards.state.isClosing && cards.inSight == nil)
  }

  /// A request that joins starts the 20 s over, and the one who waits goes back until they are over again.
  @Test
  func aRequestThatJoinsStopsIt() async {
    await bringOut(.question("push"))
    await cards.pass(.seconds(19))
    await cards.ask(.question("merge"))
    await cards.pass(.milliseconds(999))
    await cards.pass(.milliseconds(1))
    #expect(cards.position == "1 of 2" && !cards.state.isClosing)
    await cards.pass(.seconds(20))
    #expect(cards.state.isClosing)
    await cards.ask(.question("tests"))
    await cards.pass(.seconds(1))
    #expect(cards.position == "1 of 3" && !cards.state.isClosing)
  }

  /// The pointer was on the last request, not on the one that came into sight after its feature took that back.
  @Test(arguments: [false, true])
  func whatCameIntoSightSinceIsUntouched(isPointerStillThere: Bool) async {
    await bringOut(.question("push"), .question("merge"))
    await cards.pointer(isInside: true)
    if !isPointerStillThere { await cards.pointer(isInside: false) }
    await cards.pass(.seconds(1))
    await cards.takeBack("push")
    if isPointerStillThere {
      // Under the pointer it stays, switched off, until he turns the card.
      await cards.send(.nextPressed)
      #expect(cards.inSight == "merge")
      await cards.pointer(isInside: false)
    }
    #expect(cards.inSight == "merge")
    await cards.pass(.seconds(20))
    #expect(cards.state.isClosing == !isPointerStillThere)
    #expect(cards.inSight == (isPointerStillThere ? nil : "merge"))
  }

  /// One that the person called, back from the mark or as a list, he knows: it folds at once.
  @Test(arguments: [false, true])
  func aCalledCardFoldsAtOnce(isCalledFor: Bool) async {
    if isCalledFor {
      await cards.ask(.chats())
    } else {
      await bringOut(.question("push"))
      await cards.pass(.seconds(1))
      await cards.hide()
      #expect(cards.inSight == nil)
      await cards.send(.markPressed)
    }
    #expect(cards.inSight != nil)
    await cards.pass(.milliseconds(19_999))
    #expect(cards.inSight != nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil && !cards.state.isClosing)
  }

  enum Reason: CaseIterable { case alarm, vortexOpen, itsApp }

  /// What puts the card away does so at once, however far it is.
  @Test(arguments: Reason.allCases)
  func whatPutsTheCardAwayDoesNotWaitForIt(reason: Reason) async {
    await bringOut(.question("push", app: "claude"))
    await cards.pass(.seconds(22))
    #expect(cards.state.isClosing)
    switch reason {
    case .alarm: await cards.send(.alarmChanged(isUnseen: true))
    case .vortexOpen: await cards.send(.vortexOpenChanged(true))
    case .itsApp: await cards.send(.frontAppChanged("claude"))
    }
    #expect(cards.inSight == nil && !cards.state.isClosing)
  }

  /// A line of news asks nothing: it goes by itself.
  @Test
  func aLineGoesByItself() async {
    await cards.tell(.news("done"))
    await cards.pass(.milliseconds(2_999))
    #expect(cards.line == "done" && !cards.state.isClosing)
    await cards.pass(.milliseconds(1))
    #expect(cards.line == nil && !cards.state.isClosing)
  }
}
