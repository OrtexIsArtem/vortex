import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// Requests at the closed notch: the card they come out on, what the person can do with it, and the mark. The time limit
/// only stops a hang, so it is ten times longer on CI (`CI` set), whose machines have three cores.
@MainActor
@Suite(.timeLimit(.minutes(ProcessInfo.processInfo.environment["CI"] == nil ? 1 : 10)))
struct NotchCardsTests {
  let cards = CardsHarness()

  /// Asks, and lets the first second pass: the card is out, and its buttons hear.
  func bringOut(_ requests: NotchCard...) async {
    for request in requests { await cards.ask(request) }
    await cards.pass(.seconds(1.5))
  }

  // MARK: Coming out

  @Test
  func aRequestComesOutASecondAfterItCame() async {
    await cards.ask(.question("push"))
    await cards.pass(.milliseconds(999))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == "push" && cards.position == "1 of 1")
    #expect(await cards.panel(1) == ["present"])
  }

  @Test
  func oneAnsweredWithinThatSecondNeverComes() async {
    await cards.ask(.question("push"))
    await cards.pass(.milliseconds(900))
    await cards.takeBack("push")
    await cards.pass(.seconds(60))
    #expect(cards.inSight == nil && cards.state.requests.isEmpty)
    // The panel hears only of the next one.
    await bringOut(.question("merge"))
    #expect(await cards.panel(1) == ["present"])
  }

  // MARK: Answers

  @Test
  func anAnswerGoesToItsFeatureAndTheOldestLeftSlidesIn() async {
    await bringOut(.question("push"), .question("merge"), .question("tests"))
    await cards.send(.nextPressed)
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "tests" && cards.position == "3 of 3")
    await cards.press("no")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "tests", button: "no")]])
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
  }

  @Test
  func theLastAnswerPutsTheCardAway() async {
    await bringOut(.question("push"))
    await cards.press("yes")
    #expect(cards.inSight == nil && cards.state.mark == nil)
    #expect(await cards.panel(2) == ["present", "dismiss"])
    // Its feature hasn't taken it back yet: it stays silent.
    await cards.pass(.seconds(60))
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  /// A double click on the white button while a second request waits: the second click must not answer that one, whether
  /// it still means the first or already the one that slid in.
  @Test
  func aSecondClickAnswersNothing() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.press("yes", on: "push")
    await cards.press("yes", on: "push")
    await cards.pass(.milliseconds(300))
    await cards.press("yes", on: "merge")
    #expect(cards.inSight == "merge" && cards.position == "1 of 1")
    await cards.pass(.milliseconds(200))
    await cards.press("no", on: "merge")
    #expect(
      await cards.answers(2) == ["claude": [.pressed(card: "push", button: "yes"), .pressed(card: "merge", button: "no")]]
    )
  }

  @Test
  func buttonsAreDeafAsTheCardComesAndAsThePointerComesIn() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(1))
    #expect(cards.state.isDeaf)
    // The arrows never are.
    await cards.send(.nextPressed)
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(490))
    await cards.press("yes")
    await cards.hide()
    #expect(cards.position == "2 of 2" && cards.state.isDeaf)
    await cards.pass(.milliseconds(10))
    #expect(!cards.state.isDeaf)
    await cards.pointer(isInside: true)
    await cards.pass(.milliseconds(290))
    await cards.press("yes")
    #expect(cards.position == "2 of 2" && cards.state.isDeaf)
    await cards.pass(.milliseconds(10))
    await cards.press("yes")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "merge", button: "yes")]])
  }

  /// The card is a moment behind: it still draws a request that is answered or taken back.
  @Test
  func aClickOnARequestThatIsGoneDoesNothing() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.takeBack("push")
    await cards.pass(.seconds(1))
    await cards.press("yes", on: "push")
    // Nor does one on a button the card doesn't have.
    await cards.press("maybe", on: "merge")
    #expect(cards.inSight == "merge")
    await cards.press("yes", on: "merge")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "merge", button: "yes")]])
  }

  /// `open` answers nothing: the person goes to the chat, and the whole card with them. A request work waits for stays in
  /// the mark, one that was only to be seen is over.
  @Test(arguments: [NotchCard.Life.untilAnswered, .untilSeen])
  func openSendsHimThereAndFoldsTheRest(life: NotchCard.Life) async {
    await bringOut(.question("push", life: life), .question("merge"))
    await cards.press("open")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: "open")]])
    #expect(await cards.panel(2) == ["present", "dismiss"])
    #expect(cards.state.mark?.count == (life == .untilAnswered ? 2 : 1))
    // The rest folded by itself and comes along with a new one; the one they went to doesn't.
    await bringOut(.question("tests"))
    #expect(cards.inSight == "tests" && cards.position == "2 of 2")
  }

  // MARK: Several requests

  @Test
  func aNewRequestJoinsTheEndAndOnlyTheCountChanges() async {
    await bringOut(.question("push"))
    await cards.ask(.question("merge"), from: "keys")
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
    #expect(!cards.state.isDeaf)
    #expect(await cards.panel(1) == ["present"])
  }

  @Test
  func theArrowsStopAtTheEnds() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.send(.previousPressed)
    #expect(cards.position == "1 of 2")
    await cards.send(.nextPressed)
    #expect(cards.inSight == "merge" && cards.position == "2 of 2")
    await cards.send(.nextPressed)
    #expect(cards.position == "2 of 2")
    await cards.send(.previousPressed)
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
  }

  // MARK: Time

  @Test
  func afterTwentySecondsAllOfItFolds() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.milliseconds(20_900))
    #expect(cards.inSight == "push" && cards.state.mark == nil)
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
    #expect(cards.state.mark == .init(owner: "claude", count: 2, isProblem: false))
    #expect(await cards.panel(2) == ["present", "dismiss"])
  }

  @Test
  func thePointerStopsTheTimeAndLeavesAtLeastThreeSeconds() async {
    await cards.ask(.question("push"))
    await cards.pass(.seconds(6))
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(600))
    await cards.pointer(isInside: false)
    // Five of its 20 seconds had passed.
    await cards.pass(.milliseconds(14_900))
    #expect(cards.inSight == "push")
    await cards.pointer(isInside: true)
    await cards.pointer(isInside: false)
    // A tenth is left, so it has three seconds more.
    await cards.pass(.milliseconds(2_900))
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
  }

  @Test
  func aCalledCardGoesThreeSecondsAfterThePointer() async {
    await cards.ask(.question("push"))
    await cards.pass(.seconds(21))
    await cards.send(.markPressed)
    await cards.pass(.seconds(10))
    #expect(cards.inSight == "push")
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(10))
    await cards.pointer(isInside: false)
    await cards.pass(.milliseconds(2_900))
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    // It counts as put away by hand: it doesn't come along with a new one.
    await bringOut(.question("merge"))
    #expect(cards.inSight == "merge" && cards.position == "1 of 1")
  }

  @Test
  func theTimeStartsOverAsARequestJoinsOrComesIntoSight() async {
    await cards.ask(.question("push"))
    await cards.pass(.seconds(16))
    await cards.ask(.question("merge"))
    await cards.pass(.seconds(1))
    #expect(cards.position == "1 of 2")
    await cards.pass(.milliseconds(19_900))
    #expect(cards.inSight == "push")
    await cards.send(.nextPressed)
    await cards.pass(.milliseconds(19_900))
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
  }

  // MARK: Hide and the mark

  @Test
  func hideLeavesTheMarkAndShowsTheNext() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.hide()
    #expect(cards.inSight == "merge" && cards.position == "1 of 1")
    #expect(cards.state.mark == nil)
    await cards.pass(.seconds(1))
    await cards.hide()
    #expect(cards.inSight == nil && cards.state.mark?.count == 2)
    #expect(await cards.panel(2) == ["present", "dismiss"])
    #expect(await cards.answers(0).isEmpty)
  }

  @Test
  func hideOnACardCalledBackEndsIt() async {
    await bringOut(.question("push"))
    await cards.hide()
    await cards.send(.markPressed)
    await cards.pass(.seconds(1))
    await cards.hide()
    #expect(await cards.answers(1) == ["claude": [.ended(card: "push")]])
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  @Test
  func theMarkCallsAllOfThemBackTheOldestInSight() async {
    await bringOut(.question("push"), .question("merge"), .question("tests"))
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    await cards.hide()
    await cards.pass(.seconds(20))
    #expect(cards.state.mark?.count == 3)
    await cards.send(.markPressed)
    #expect(cards.inSight == "push" && cards.position == "1 of 3")
    #expect(cards.state.mark == nil)
    #expect(await cards.panel(3) == ["present", "dismiss", "present called"])
  }

  @Test
  func aNewRequestOpensOnItselfWithTheFoldedAndNotTheHidden() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.hide()
    await cards.pass(.seconds(20))
    #expect(cards.state.mark?.count == 2)
    await bringOut(.question("tests"))
    #expect(cards.inSight == "tests" && cards.position == "2 of 2")
    await cards.send(.previousPressed)
    #expect(cards.inSight == "merge")
  }

  /// The mark belongs to the feature whose request is the oldest in it.
  @Test
  func aProblemThatStartsInTheMarkComesOutOnlyWhenCalled() async {
    await cards.ask(.problem("limits"), from: "keys")
    await cards.pass(.milliseconds(999))
    #expect(cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil && cards.state.mark == .init(owner: "keys", count: 1, isProblem: true))
    await bringOut(.question("push"))
    #expect(cards.inSight == "push" && cards.position == "1 of 1")
    await cards.pass(.seconds(20))
    #expect(cards.state.mark == .init(owner: "keys", count: 2, isProblem: true))
    await cards.send(.markPressed)
    #expect(cards.inSight == "limits" && cards.position == "1 of 2")
  }

  // MARK: Taken back, rewritten

  @Test
  func takenBackInSightItGoesAtOnce() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.takeBack("push")
    #expect(cards.inSight == "merge" && cards.position == "1 of 1")
    await cards.takeBack("merge")
    #expect(cards.inSight == nil && cards.state.requests.isEmpty)
    #expect(await cards.panel(2) == ["present", "dismiss"])
  }

  @Test
  func underThePointerItStaysSwitchedOffUntilThePointerLeaves() async {
    await bringOut(.question("push"))
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(1))
    await cards.takeBack("push")
    #expect(cards.inSight == "push" && cards.state.isOver)
    await cards.press("yes")
    await cards.pass(.seconds(60))
    #expect(cards.inSight == "push" && cards.state.isOver)
    await cards.pointer(isInside: false)
    #expect(cards.inSight == nil && cards.state.requests.isEmpty)
    #expect(await cards.answers(0).isEmpty)
  }

  /// It goes too as the person turns the card or presses Hide.
  @Test(arguments: [false, true])
  func takenBackUnderThePointerItGoesAsHeTurnsTheCardOrHidesIt(hides: Bool) async {
    await bringOut(.question("push"), .question("merge"), .question("tests"))
    await cards.send(.nextPressed)
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(1))
    await cards.takeBack("merge")
    #expect(cards.inSight == "merge" && cards.position == "2 of 3")
    if hides { await cards.hide() } else { await cards.send(.nextPressed) }
    #expect(cards.inSight == (hides ? "push" : "tests"))
    #expect(cards.position == (hides ? "1 of 2" : "2 of 2"))
    #expect(!cards.state.isOver && cards.state.requests.count == 2)
  }

  /// As limits do every few seconds: new words, and nothing else new.
  @Test
  func aRewrittenCardKeepsItsPlaceAndItsTime() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(11))
    await cards.send(.nextPressed)
    await cards.pass(.seconds(10))
    await cards.ask(.question("merge", text: "Tests passed"))
    #expect(cards.state.inSight?.text == "Tests passed" && cards.position == "2 of 2")
    #expect(!cards.state.isDeaf)
    await cards.pass(.milliseconds(9_900))
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
    // Nor does a new word bring it out again.
    await cards.ask(.question("merge", text: "Tests passed twice"))
    await cards.pass(.seconds(60))
    #expect(cards.inSight == nil && cards.state.mark?.count == 2)
  }

  @Test
  func writtenAgainAfterItWasTakenBackItIsNew() async {
    await bringOut(.question("push"))
    await cards.press("yes")
    await cards.takeBack("push")
    await cards.ask(.question("push"))
    #expect(cards.inSight == nil)
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push")
    // Also under the pointer, where the one taken back still stands: it makes way, and the new one comes in its time.
    await cards.pointer(isInside: true)
    await cards.takeBack("push")
    #expect(cards.state.isOver)
    await cards.ask(.question("push"))
    #expect(cards.inSight == nil)
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push" && !cards.state.isOver)
  }
}
