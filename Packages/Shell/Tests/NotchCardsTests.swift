import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// Requests at the closed notch: the card they come out on, what the person can do with it, and the mark. The time limit
/// only stops a hang, so it is long: on a busy Mac, or on CI's three cores, the longest take over a minute.
@MainActor
@Suite(.timeLimit(.minutes(10)))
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
    #expect(cards.panel == ["present"])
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
    #expect(cards.panel == ["present"])
  }

  // MARK: Answers

  @Test
  func anAnswerGoesToItsFeatureAndTheOldestLeftSlidesIn() async {
    await bringOut(.question("push"), .question("merge"), .question("tests"))
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "tests" && cards.position == "3 of 3")
    await cards.press("no")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "tests", button: "no")]])
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
  }

  /// So the questions of one request go by one after another. After Hide the oldest comes, as he puts off what is in sight.
  @Test(arguments: [false, true])
  func afterAnAnswerTheNextOneComes(hides: Bool) async {
    await bringOut(.question("push"), .question("merge"), .question("tests"), .question("docs"))
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    for next in hides ? ["push", "tests", "docs"] : ["tests", "docs", "push"] {
      if hides { await cards.hide() } else { await cards.press("yes") }
      #expect(cards.inSight == next)
      await cards.pass(.seconds(1))
    }
  }

  @Test
  func theLastAnswerPutsTheCardAway() async {
    await bringOut(.question("push"))
    await cards.press("yes")
    #expect(cards.inSight == nil && cards.state.mark == nil)
    #expect(cards.panel == ["present", "dismiss"])
    // Its feature hasn't taken it back yet: it stays silent.
    await cards.pass(.seconds(60))
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  /// A double click on the white button while a second request waits: the second click must not answer that one, whether
  /// it still means the first or already the one that slid in. That comes once the answer has been seen, and is deaf for
  /// half a second from then on.
  @Test
  func aSecondClickAnswersNothing() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.press("yes", on: "push")
    await cards.press("yes", on: "push")
    await cards.pass(.seconds(CardMotion.hold) + .milliseconds(499))
    await cards.press("yes", on: "merge")
    #expect(cards.inSight == "merge" && cards.position == "1 of 1")
    await cards.pass(.milliseconds(1))
    await cards.press("no", on: "merge")
    #expect(
      await cards.answers(2) == ["claude": [.pressed(card: "push", button: "yes"), .pressed(card: "merge", button: "no")]]
    )
  }

  @Test
  func buttonsAreDeafAsTheCardComesAndAsThePointerComesIn() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(1.25))
    #expect(cards.state.isDeaf)
    // The arrows hear sooner.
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

  /// It comes out over a pointer at rest, which may be clicking there again and again: it is deaf for twice as long, but
  /// only until the pointer has moved on it.
  @Test(arguments: [false, true])
  func aCardOverThePointerIsDeafForLonger(moves: Bool) async {
    cards.isPlaceTaken = true
    cards.restPointer()
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(1.25))
    #expect(cards.inSight == "push")
    if moves { await cards.pointer(isInside: true) }
    await cards.pass(.milliseconds(moves ? 249 : 749))
    await cards.press("yes")
    #expect(cards.inSight == "push" && cards.state.isDeaf)
    await cards.pass(.milliseconds(51))
    #expect(!cards.state.isDeaf)
    // The next one comes as he is at it.
    await cards.press("yes")
    await cards.pass(.milliseconds(620))
    #expect(cards.inSight == "merge" && !cards.state.isDeaf)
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
  /// the mark, one that was only to be seen is over, and its feature hears so.
  @Test(arguments: [NotchCard.Life.untilAnswered, .untilSeen])
  func openSendsHimThereAndFoldsTheRest(life: NotchCard.Life) async {
    await bringOut(.question("push", life: life), .question("merge"))
    await cards.press("open")
    let ends: [NotchCardAnswer] = life == .untilSeen ? [.ended(card: "push")] : []
    #expect(await cards.answers(1 + ends.count) == ["claude": [.pressed(card: "push", button: "open")] + ends])
    #expect(cards.panel == ["present", "dismiss"])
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
    #expect(cards.panel == ["present"])
  }

  @Test
  func theArrowsStopAtTheEnds() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.send(.previousPressed)
    #expect(cards.position == "1 of 2")
    await cards.send(.nextPressed)
    #expect(cards.inSight == "merge" && cards.position == "2 of 2")
    await cards.pass(.seconds(1))
    await cards.send(.nextPressed)
    #expect(cards.position == "2 of 2")
    await cards.send(.previousPressed)
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
  }

  /// A double click on an arrow: at the second one the card still slides, and either arrow may be under the pointer.
  @Test
  func aDoubleClickOnAnArrowTurnsTheCardOnce() async {
    await bringOut(.question("push"), .question("merge"), .question("tests"))
    await cards.send(.nextPressed)
    await cards.pass(.milliseconds(249))
    await cards.send(.nextPressed)
    #expect(cards.inSight == "merge")
    await cards.send(.previousPressed)
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(1))
    await cards.send(.nextPressed)
    #expect(cards.inSight == "tests")
  }

  // MARK: Time

  @Test
  func afterTwentySecondsAllOfItFolds() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(1))
    await cards.touch()
    await cards.pass(.milliseconds(19_900))
    #expect(cards.inSight == "push" && cards.state.mark == nil)
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
    #expect(cards.state.mark == .init(owner: "claude", count: 2, isProblem: false))
    #expect(cards.panel == ["present", "dismiss"])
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
    await bringOut(.question("push"))
    await cards.pass(.untilItFolds)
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
    await cards.touch()
    await cards.pass(.milliseconds(19_900))
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
  }

  /// The time that starts over stands still under the pointer too.
  @Test
  func turnedUnderThePointerItStays() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.pointer(isInside: true)
    await cards.send(.nextPressed)
    await cards.pass(.seconds(600))
    #expect(cards.inSight == "merge")
    await cards.pointer(isInside: false)
    await cards.pass(.milliseconds(19_900))
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(100))
    #expect(cards.inSight == nil)
  }

  /// A panel says where the pointer is as it comes out, also when it only takes the place of one on another display.
  @Test
  func toHearAgainWhereThePointerIsChangesNothing() async {
    await bringOut(.question("push"))
    await cards.pointer(isInside: true)
    await cards.pass(.milliseconds(300))
    await cards.pointer(isInside: true)
    #expect(!cards.state.isDeaf)
    await cards.pointer(isInside: false)
    await cards.pass(.seconds(19))
    await cards.pointer(isInside: false)
    #expect(cards.inSight == "push")
    // Half a second had passed before the pointer came.
    await cards.pass(.milliseconds(500))
    #expect(cards.inSight == nil)
  }

  /// Of two actions one right after the other, the second one's moment counts, whichever effect begins first.
  @Test
  func quickActionsLookAgainAtTheLastOnesMoment() async {
    await bringOut(.question("push"), .question("merge"))
    for _ in 1...40 {
      await cards.send(.pointerChanged(isInside: true), .pointerChanged(isInside: false), .nextPressed)
      #expect(cards.state.isDeaf)
      await cards.pass(.milliseconds(500))
      #expect(!cards.state.isDeaf)
      await cards.send(.previousPressed)
    }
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
    #expect(cards.panel == ["present", "dismiss"])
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

  /// The card was called back, but not the request that joined it: its first Hide means "later" as any other's.
  @Test
  func theFirstHideOfWhatJoinedACalledCardLeavesItInTheMark() async {
    await bringOut(.question("push"))
    await cards.hide()
    await cards.send(.markPressed)
    await bringOut(.question("merge"))
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
    await cards.press("yes")
    await cards.pass(.seconds(1))
    await cards.hide()
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.send(.markPressed)
    await cards.pass(.seconds(1))
    await cards.hide()
    #expect(cards.state.mark == nil)
    #expect(await cards.answers(2) == ["claude": [.pressed(card: "push", button: "yes"), .ended(card: "merge")]])
  }

  /// Nor does it count as put away by hand when it goes by itself: it comes back, alone or with the next one.
  @Test(arguments: [false, true])
  func whatJoinedACalledCardComesBackByItself(vortexOpens: Bool) async {
    await bringOut(.question("push"))
    await cards.hide()
    await cards.send(.markPressed)
    await bringOut(.question("merge"))
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
    if vortexOpens {
      await cards.send(.vortexOpenChanged(true), .vortexOpenChanged(false))
      await cards.pass(.seconds(1))
      #expect(cards.inSight == "merge" && cards.position == "1 of 1")
    } else {
      await cards.pass(.seconds(20))
      #expect(cards.inSight == nil && cards.state.mark?.count == 2)
      await bringOut(.question("tests"))
      #expect(cards.inSight == "tests" && cards.position == "2 of 2")
    }
  }

  @Test
  func theMarkCallsAllOfThemBackTheOldestInSight() async {
    await bringOut(.question("push"), .question("merge"), .question("tests"))
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    await cards.hide()
    await cards.pass(.untilItFolds)
    #expect(cards.state.mark?.count == 3)
    await cards.send(.markPressed)
    #expect(cards.inSight == "push" && cards.position == "1 of 3")
    #expect(cards.state.mark == nil)
    #expect(cards.panel == ["present", "dismiss", "present called"])
  }

  @Test
  func aNewRequestOpensOnItselfWithTheFoldedAndNotTheHidden() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.hide()
    await cards.pass(.untilItFolds)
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
    await cards.pass(.untilItFolds)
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
    #expect(cards.panel == ["present", "dismiss"])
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

  /// While it was still deaf to him he couldn't have answered it: it goes at once, whether it has just come into sight or
  /// the pointer to it.
  @Test(arguments: [false, true])
  func takenBackBeforeItHeardHimItGoesAtOnceAlsoUnderThePointer(isAnswered: Bool) async {
    await bringOut(.question("push"), .question("merge"))
    if isAnswered {
      await cards.pointer(isInside: true)
      await cards.pass(.seconds(1))
      await cards.press("yes")
      #expect(cards.inSight == "merge" && cards.state.isDeaf)
      // The answer stays for a moment, and only then the next one's half second begins.
      await cards.pass(.seconds(CardMotion.hold) + .milliseconds(499))
      await cards.takeBack("merge")
      #expect(cards.inSight == nil && cards.state.requests.count == 1)
    } else {
      await cards.pointer(isInside: true)
      await cards.pass(.milliseconds(299))
      await cards.takeBack("push")
      #expect(cards.inSight == "merge" && !cards.state.isOver)
    }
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

  /// Its feature took it back itself, so it hears nothing more of it, however the request goes.
  @Test(arguments: [false, true])
  func aRequestTakenBackIsNotSaidToHaveEnded(hides: Bool) async {
    await bringOut(.question("push", life: .untilSeen, app: "claude"))
    await cards.pass(.untilItFolds)
    await cards.send(.markPressed)
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(1))
    await cards.takeBack("push")
    #expect(cards.state.isOver)
    if hides { await cards.hide() } else { await cards.send(.frontAppChanged("claude")) }
    #expect(cards.inSight == nil && cards.state.requests.isEmpty)
    await bringOut(.question("merge", life: .untilSeen, app: "claude"))
    await cards.send(.frontAppChanged("safari"))
    await cards.send(.frontAppChanged("claude"))
    #expect(await cards.answers(1) == ["claude": [.ended(card: "merge")]])
  }

  /// As limits do every few seconds: new words, and nothing else new.
  @Test
  func aRewrittenCardKeepsItsPlaceAndItsTime() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(11))
    await cards.send(.nextPressed)
    await cards.touch()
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

  /// The click may be meant for the question that was there, so another one, or other answers, are deaf at first. Its
  /// time goes on, and what changes out of sight is nothing to him.
  @Test
  func anotherQuestionUnderTheSameIDIsDeafAtFirst() async {
    await cards.ask(.question("push"), .question("merge"))
    await cards.pass(.seconds(10))
    await cards.touch()
    await cards.ask(.question("merge", title: "Merge now?"))
    #expect(!cards.state.isDeaf)
    var other = NotchCard.question("push", title: "Delete the branch?")
    await cards.ask(other)
    await cards.press("yes")
    await cards.pass(.milliseconds(499))
    await cards.press("yes")
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    #expect(!cards.state.isDeaf)
    other.buttons.removeLast()
    await cards.ask(other)
    #expect(cards.state.isDeaf)
    await cards.pass(.milliseconds(10_499))
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil)
  }

  @Test
  func writtenAgainAfterItWasTakenBackItIsNew() async {
    await bringOut(.question("push"))
    await cards.press("yes")
    // Without that it stays silent, whatever it says.
    await cards.ask(.question("push", title: "It didn't arrive"))
    await cards.pass(.seconds(60))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    await cards.takeBack("push")
    await cards.ask(.question("push"))
    #expect(cards.inSight == nil)
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push")
    // Also under the pointer, where the one taken back still stands: it makes way, and the new one comes in its time.
    await cards.pointer(isInside: true)
    await cards.pass(.milliseconds(500))
    await cards.takeBack("push")
    #expect(cards.state.isOver)
    await cards.ask(.question("push"))
    #expect(cards.inSight == nil)
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push" && !cards.state.isOver)
  }

  // MARK: Waiting for its moment

  @Test
  func itsAppInFrontOnlyLightsTheMarkAfterThirtySeconds() async {
    await cards.send(.frontAppChanged("claude"))
    await cards.ask(.question("push", life: .untilSeen, app: "claude"))
    await cards.pass(.milliseconds(30_999))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    // The app is in front as it was: it hasn't come forward.
    await cards.send(.frontAppChanged("claude"))
    await cards.pass(.seconds(600))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1 && cards.flashes == 0)
  }

  @Test
  func leavingItsAppEarlyLightsTheMarkAtOnce() async {
    await cards.send(.frontAppChanged("claude"))
    await cards.ask(.question("push", app: "claude"))
    await cards.pass(.seconds(10))
    await cards.send(.frontAppChanged("safari"))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.pass(.seconds(600))
    #expect(cards.inSight == nil)
    // It went there by itself, so it comes along with a new one.
    await bringOut(.question("merge"))
    #expect(cards.position == "2 of 2")
  }

  /// Also a problem says nothing at the notch while the app that shows it is in front.
  @Test
  func aProblemWaitsForItsAppToo() async {
    await cards.send(.frontAppChanged("claude"))
    await cards.ask(.problem("limits", app: "claude"))
    await cards.pass(.seconds(10))
    #expect(cards.state.mark == nil)
    await cards.send(.frontAppChanged("safari"))
    #expect(cards.state.mark?.isProblem == true)
    await bringOut(.question("push"))
    #expect(cards.position == "1 of 1")
  }

  /// The one who waits falls asleep over a mark in which nothing changes, and no timer is left for it. It wakes as
  /// something does; a problem worries it, however long.
  @Test
  func theOneWhoWaitsFallsAsleepAfterTwoMinutes() async {
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1))
    await cards.touch()
    await cards.pass(.seconds(20))
    #expect(cards.state.mark?.mood == .waiting)
    await cards.pass(.milliseconds(119_900))
    #expect(cards.state.mark?.mood == .waiting && cards.state.nextLook != nil)
    await cards.pass(.milliseconds(100))
    #expect(cards.state.mark?.mood == .asleep && cards.state.nextLook == nil)
    await cards.ask(.problem("limits"))
    await cards.pass(.seconds(1))
    #expect(cards.state.mark?.mood == .worried)
    await cards.pass(.seconds(600))
    #expect(cards.state.mark?.mood == .worried)
    await cards.takeBack("limits")
    #expect(cards.state.mark?.mood == .waiting)
    await cards.send(.markPressed)
    #expect(cards.state.mark == nil && !cards.state.isMarkAsleep)
  }

  /// Its app shows it: what was only to be seen is over, wherever it is; what work waits for leaves the card for the mark.
  @Test
  func itsAppComingForwardEndsWhatWasOnlyToBeSeen() async {
    await cards.ask(.question("new", life: .untilSeen, app: "claude"))
    await cards.send(.frontAppChanged("claude"))
    #expect(await cards.answers(1) == ["claude": [.ended(card: "new")]])
    await cards.send(.frontAppChanged("safari"))
    await bringOut(
      .question("hidden", life: .untilSeen, app: "claude"),
      .question("out", life: .untilSeen, app: "claude"),
      .question("push", app: "claude"),
      .question("other", life: .untilSeen, app: "xcode")
    )
    await cards.hide()
    #expect(cards.inSight == "out" && cards.position == "1 of 3")
    await cards.send(.frontAppChanged("claude"))
    #expect(
      await cards.answers(3)
        == ["claude": [.ended(card: "new"), .ended(card: "hidden"), .ended(card: "out")]]
    )
    #expect(cards.inSight == "other" && cards.position == "1 of 1")
    await cards.pass(.untilItFolds)
    #expect(cards.state.mark?.count == 2)
  }

  @Test
  func anOpenVortexHoldsItUntilASecondAfterItCloses() async {
    await cards.send(.vortexOpenChanged(true))
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    #expect(await cards.flashes(1) == 1)
    await cards.pass(.seconds(150))
    await cards.send(.vortexOpenChanged(false))
    await cards.pass(.milliseconds(999))
    #expect(cards.inSight == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == "push")
    // Opened over the card it puts it away, and the card comes back as it did the first time, without another flash.
    await cards.send(.vortexOpenChanged(false))
    #expect(cards.inSight == "push")
    await cards.send(.vortexOpenChanged(true))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.send(.vortexOpenChanged(false))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push" && cards.flashes == 1)
    // One called back counts as put away by hand.
    await cards.pass(.untilItFolds)
    await cards.send(.markPressed)
    await cards.send(.vortexOpenChanged(true))
    await cards.send(.vortexOpenChanged(false))
    await cards.pass(.seconds(600))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
  }

  /// Its app had shown it for 30 s, and it came along with another one: from then on it waits as that one does.
  @Test
  func onceOutItWaitsAsTheOthersDo() async {
    await cards.send(.frontAppChanged("claude"))
    await cards.ask(.question("push", app: "claude"))
    await cards.pass(.seconds(31))
    await cards.send(.frontAppChanged("safari"))
    await bringOut(.question("merge"))
    #expect(cards.position == "2 of 2")
    await cards.send(.vortexOpenChanged(true), .vortexOpenChanged(false))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
  }

  /// It has been out, so he may know of it: the mark says that it waits again, and nothing flashes.
  @Test
  func whatWasOutWaitsAgainWithoutAFlash() async {
    await bringOut(.question("push"))
    await cards.send(.vortexOpenChanged(true))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    #expect(cards.state.flashes == 0)
  }

  @Test
  func anAlarmHoldsItSixtySecondsAtMost() async {
    await cards.send(.alarmChanged(isUnseen: true))
    await cards.ask(.question("push"))
    await cards.pass(.milliseconds(59_999))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == "push" && cards.flashes == 0)
  }

  @Test
  func anAlarmPutsAnOpenCardAwayAndItComesBack() async {
    await bringOut(.question("push"))
    await cards.send(.alarmChanged(isUnseen: true))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.pass(.seconds(10))
    #expect(cards.inSight == nil)
    await cards.send(.alarmChanged(isUnseen: false))
    await cards.pass(.milliseconds(999))
    #expect(cards.inSight == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == "push" && cards.flashes == 0)
  }

  /// He sees an alarm by pointing at the notch, and the card would stand right there. The last reading was before that. As
  /// long as the pointer moves there no card comes out under it.
  @Test
  func pointingAtTheNotchToSeeAnAlarmBringsNoCardOutUnderAPointerThatMoves() async {
    await bringOut(.question("push"))
    await cards.send(.alarmChanged(isUnseen: true))
    await cards.pass(.milliseconds(5_100))
    cards.isPlaceTaken = true
    await cards.send(.alarmChanged(isUnseen: false))
    await cards.pass(.seconds(10))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    cards.isPlaceTaken = false
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push")
  }

  @Test
  func awayLightsTheMarkFlashesOnceAndWaitsHoweverLong() async {
    cards.leave()
    await cards.pass(.seconds(60))
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    #expect(await cards.flashes(1) == 1)
    await cards.pass(.seconds(600))
    #expect(cards.inSight == nil)
    // He is read once a second while he is away; the card comes a second after he is seen back.
    cards.comeBack()
    await cards.pass(.milliseconds(1_999))
    #expect(cards.inSight == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == "push" && cards.flashes == 1)
  }

  @Test
  func typingHoldsItUntilAPauseAndLightsTheMarkAfterFiveSeconds() async {
    cards.startTyping()
    await cards.ask(.question("push"))
    await cards.pass(.milliseconds(5_999))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.pass(.seconds(60))
    cards.stopTyping()
    await cards.pass(.milliseconds(999))
    #expect(cards.inSight == nil)
    // The pause is seen at the next reading, a quarter of a second later at most.
    await cards.pass(.milliseconds(251))
    #expect(cards.inSight == "push" && cards.flashes == 0)
    // On a card that is out a new one takes no place and stops nobody.
    cards.startTyping()
    await cards.ask(.question("merge"))
    await cards.pass(.seconds(1))
    #expect(cards.position == "1 of 2")
  }

  /// The pointer moves where the card would stand, or a mouse button is held down, also at rest, as while something is dragged.
  @Test(arguments: [false, true])
  func aPointerAtWorkInItsPlaceHoldsIt(isDragging: Bool) async {
    if isDragging { cards.isMouseDown = true } else { cards.isPlaceTaken = true }
    if isDragging { cards.restPointer() }
    await cards.ask(.question("push"))
    await cards.pass(.milliseconds(5_999))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.pass(.seconds(150))
    #expect(cards.inSight == nil && cards.flashes == 0)
    if isDragging { cards.isMouseDown = false } else { cards.isPlaceTaken = false }
    await cards.pass(.milliseconds(250))
    #expect(cards.inSight == "push")
    // On a card that is out a new one takes no more place.
    if isDragging { cards.isMouseDown = true } else { cards.isPlaceTaken = true }
    await cards.ask(.question("merge"))
    await cards.pass(.seconds(1))
    #expect(cards.position == "1 of 2")
  }

  /// He has answered, and his hand rests: the pointer is still where he clicked, and the next one comes out under it.
  @Test
  func aPointerAtRestInItsPlaceHoldsNothing() async {
    await bringOut(.question("push"))
    cards.isPlaceTaken = true
    await cards.press("yes")
    cards.restPointer()
    await cards.pass(.seconds(3))
    await cards.ask(.question("merge"))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "merge" && cards.position == "1 of 1")
  }

  /// It moves on for a while: the card comes in its first pause, seen a quarter of a second later at most.
  @Test
  func aPauseOfThePointerLetsItOut() async {
    cards.isPlaceTaken = true
    await cards.ask(.question("push"))
    await cards.pass(.seconds(3))
    cards.restPointer()
    await cards.pass(.milliseconds(999))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    await cards.pass(.milliseconds(251))
    #expect(cards.inSight == "push")
  }

  /// He types, then points where the card would stand, and types on: he is busy all the time, so the mark shows after 5 s.
  @Test
  func typingAndPointingInTurnIsOneWhile() async {
    cards.isPlaceTaken = true
    await cards.ask(.question("push"))
    for _ in 1...2 {
      cards.startTyping()
      await cards.pass(.seconds(1.5))
      cards.stopTyping()
      await cards.pass(.seconds(1.5))
    }
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
  }

  /// With only the mark he is read once a minute: a new request waits until he is read again.
  @Test
  func whatHeDidUpToAMinuteAgoLetsNothingOut() async {
    await cards.ask(.question("push"))
    await cards.pass(.seconds(30))
    cards.startTyping()
    await cards.ask(.question("merge"))
    await cards.pass(.seconds(2))
    #expect(cards.inSight == nil)
  }

  /// The mark brings all of it back whatever would hold it.
  @Test
  func theMarkCallsThemWhateverHoldsThem() async {
    cards.isPlaceTaken = true
    await cards.send(.alarmChanged(isUnseen: true))
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1))
    #expect(cards.state.mark?.count == 1)
    await cards.send(.markPressed)
    #expect(cards.inSight == "push")
    await cards.pass(.seconds(10))
    #expect(cards.inSight == "push")
  }

  // MARK: Called for

  /// The person wants it now: nothing that holds the others back holds this one, not even its first second.
  @Test(arguments: Hold.allCases)
  func aCalledForCardComesWhateverHoldsOthersBack(hold: Hold) async {
    switch hold {
    case .itsApp: await cards.send(.frontAppChanged("claude"))
    case .vortexOpen: await cards.send(.vortexOpenChanged(true))
    case .alarm: await cards.send(.alarmChanged(isUnseen: true))
    case .away:
      cards.leave()
      await cards.pass(.seconds(60))
    case .typing: cards.startTyping()
    case .placeTaken: cards.isPlaceTaken = true
    }
    await bringOut(.question("push", app: "claude"))
    #expect(cards.inSight == nil && cards.state.requests.first?.held?.by == hold)
    await cards.ask(.chats(app: "claude"))
    #expect(cards.inSight == "chats" && cards.position == "1 of 1")
    #expect(cards.panel == ["present called"])
  }

  /// It stays alone: what was out waits in the mark, and what comes meanwhile until it has gone.
  @Test
  func whatWasOutFoldsAndNewOnesWait() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.ask(.chats())
    #expect(cards.inSight == "chats" && cards.position == "1 of 1")
    await cards.ask(.question("tests"))
    await cards.pass(.milliseconds(19_999))
    #expect(cards.inSight == "chats" && cards.position == "1 of 1")
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == "tests" && cards.position == "3 of 3")
    #expect(cards.panel == ["present", "present called", "present"])
  }

  enum End: CaseIterable { case time, pointerLeft, hide, vortexOpen, alarm, another }

  /// Whatever ends it, its feature hears of it, and nothing is left at the notch.
  @Test(arguments: End.allCases)
  func itNeverGoesIntoTheMark(end: End) async {
    await cards.ask(.chats())
    await cards.pass(.seconds(1))
    switch end {
    case .time:
      await cards.pass(.milliseconds(18_999))
      #expect(cards.inSight == "chats")
      await cards.pass(.milliseconds(1))
    case .pointerLeft:
      await cards.pointer(isInside: true)
      await cards.pass(.seconds(600))
      await cards.pointer(isInside: false)
      await cards.pass(.milliseconds(2_999))
      #expect(cards.inSight == "chats")
      await cards.pass(.milliseconds(1))
    case .hide: await cards.hide()
    case .vortexOpen: await cards.send(.vortexOpenChanged(true))
    case .alarm: await cards.send(.alarmChanged(isUnseen: true))
    case .another: await cards.ask(.chats("example"), from: "keys")
    }
    #expect(await cards.answers(1) == ["claude": [.ended(card: "chats")]])
    #expect(cards.inSight == (end == .another ? "example" : nil) && cards.state.mark == nil)
    await cards.takeBack("chats")
    #expect(await cards.answers(1) == ["claude": [.ended(card: "chats")]])
  }

  @Test
  func takenBackItGoesAtOnceAlsoUnderThePointer() async {
    await cards.ask(.chats())
    #expect(cards.inSight == "chats")
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(1))
    await cards.takeBack("chats")
    #expect(cards.inSight == nil && cards.state.requests.isEmpty)
    #expect(await cards.answers(0).isEmpty)
  }

  // MARK: A box

  /// Allowed is only what was shown to its end: this request's text and no other's.
  @Test
  func allowIsDeafUntilTheEndWasInSight() async {
    await bringOut(.permission("push", "git push"), .permission("merge", "git merge"))
    await cards.pass(.seconds(5))
    await cards.press("allow")
    await cards.read(.permission("merge", "git merge"))
    await cards.press("allow")
    #expect(cards.position == "1 of 2")
    await cards.read()
    await cards.press("allow")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: "allow")]])
    await cards.pass(.seconds(1))
    await cards.press("allow")
    #expect(cards.inSight == "merge")
  }

  @Test(arguments: ["deny", "open"])
  func denyAndOpenChatDontWaitForIt(button: String) async {
    await bringOut(.permission("push", "git push"))
    await cards.press(button)
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: button)]])
  }

  /// Another text, or another warning, has to be read anew. A click may still be meant for the last one, and that one's
  /// view may be a moment behind.
  @Test
  func aChangedBoxIsUnreadAndDeaf() async {
    let last = NotchCard.permission("push", "rm a.txt")
    await bringOut(last)
    await cards.read()
    await cards.ask(.permission("push", "rm a.txt", warning: "Deletes files"))
    await cards.pass(.seconds(1))
    await cards.press("allow")
    await cards.ask(.permission("push", "rm b.txt", warning: "Deletes files"))
    await cards.pass(.seconds(1))
    await cards.read(last)
    await cards.press("allow")
    #expect(cards.inSight == "push")
    await cards.ask(.permission("push", "rm c.txt"))
    await cards.read()
    await cards.pass(.milliseconds(499))
    for button in ["allow", "deny", "open"] { await cards.press(button) }
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    await cards.press("allow")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: "allow")]])
  }

  /// "Deny" too: a click on its way meant the card as it was.
  @Test
  func aWarningThatComesIsDeaf() async {
    await bringOut(.permission("push", "rm a.txt"))
    await cards.pass(.seconds(1))
    await cards.ask(.permission("push", "rm a.txt", warning: "Deletes files"))
    await cards.pass(.milliseconds(499))
    await cards.press("deny")
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    await cards.press("deny")
    #expect(cards.inSight == nil)
  }

  /// What is drawn says so: grey until all of it was in sight.
  @Test
  func theCardIsDrawnAsItWasRead() async {
    func isRead() -> Bool? { if case let .card(page)? = CardContent(cards.state) { page.isReady } else { nil } }
    await bringOut(.permission("push", "git push"))
    #expect(isRead() == false)
    await cards.read()
    #expect(isRead() == true)
  }

  @Test
  func turnedAwayAndBackItStaysRead() async {
    await bringOut(.permission("push", "git push"), .permission("merge", "git merge"))
    await cards.read()
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    await cards.press("allow")
    #expect(cards.inSight == "merge")
    await cards.send(.previousPressed)
    await cards.pass(.seconds(1))
    await cards.press("allow")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: "allow")]])
  }

  // MARK: Rows

  /// The options of a question are rows too. Once it is over they take no click.
  @Test(arguments: [false, true])
  func anOptionSendsItsIdUntilTheRequestIsOver(isOver: Bool) async {
    var question = NotchCard.chats("ask")
    question.isCalledFor = false
    await bringOut(question)
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(1))
    if isOver { await cards.takeBack("ask") }
    #expect(cards.inSight == "ask" && cards.state.isOver == isOver)
    await cards.press("b")
    #expect(cards.inSight == (isOver ? "ask" : nil))
    #expect(await cards.answers(isOver ? 0 : 1) == (isOver ? [:] : ["claude": [.pressed(card: "ask", button: "b")]]))
  }

  /// A row answers as a button does, and as late; one that leads nowhere takes no click.
  @Test
  func aRowSendsItsId() async {
    await cards.ask(.chats())
    await cards.pass(.milliseconds(499))
    await cards.press("b")
    await cards.pass(.milliseconds(1))
    await cards.press("c")
    #expect(cards.inSight == "chats")
    await cards.press("b")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "chats", button: "b")]])
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  /// It comes out in place of the card with the row, with all that the mark holds beside it, and from then on they are as if
  /// called back from the mark: so the questions of one chat go by one after another.
  @Test
  func aRowBringsOutTheCardItNames() async {
    await bringOut(.question("push"), .question("merge"))
    await cards.ask(.chats(opens: "merge"))
    await cards.pass(.milliseconds(500))
    await cards.press("a")
    #expect(await cards.answers(1) == ["claude": [.ended(card: "chats")]])
    #expect(cards.inSight == "merge" && cards.position == "2 of 2" && cards.state.isDeaf && cards.state.mark == nil)
    // The row stays lit for a moment before the card comes.
    await cards.pass(.seconds(CardMotion.hold) + .milliseconds(499))
    await cards.hide()
    #expect(cards.inSight == "merge")
    await cards.pass(.milliseconds(1))
    await cards.hide()
    #expect(await cards.answers(2) == ["claude": [.ended(card: "chats"), .ended(card: "merge")]])
    #expect(cards.inSight == "push" && cards.position == "1 of 1")
    await cards.pass(.milliseconds(500))
    await cards.hide()
    #expect(cards.inSight == nil && cards.state.mark == nil)
    #expect(cards.panel == ["present", "present called", "present called", "dismiss"])
  }

  /// The panel hears of each card that takes another's place: only it knows that the pointer is on it already.
  @Test
  func thePanelHearsOfTheCardThatARowBringsOut() async {
    await bringOut(.question("push"))
    await cards.pass(.milliseconds(500))
    await cards.hide()
    var list = NotchCard.chats("list", opens: "push")
    list.isCalledFor = false
    await bringOut(list)
    await cards.pass(.milliseconds(500))
    await cards.press("a")
    #expect(cards.inSight == "push")
    #expect(cards.panel == ["present", "dismiss", "present", "present called"])
  }

  /// It has been answered a moment ago, or was never there.
  @Test(arguments: ["push", "gone"])
  func aRowWhoseCardIsGoneDoesNothing(card: String) async {
    await bringOut(.question("push"))
    await cards.press("yes")
    await cards.ask(.chats(opens: card))
    await cards.pass(.seconds(1))
    await cards.press("a")
    #expect(cards.inSight == "chats")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: "yes")]])
  }

  /// Another chat may have come under the pointer. How long one has waited changes nothing of what a click does.
  @Test
  func changedRowsAreDeafAtFirst() async {
    var chats = NotchCard.chats()
    await cards.ask(chats)
    await cards.pass(.seconds(1))
    chats.rows[0].note = "waits 4 min"
    await cards.ask(chats)
    #expect(!cards.state.isDeaf)
    chats.rows.swapAt(0, 1)
    await cards.ask(chats)
    await cards.pass(.milliseconds(499))
    await cards.press("a")
    #expect(cards.inSight == "chats" && cards.state.isDeaf)
    await cards.pass(.milliseconds(1))
    #expect(!cards.state.isDeaf)
  }

  // MARK: Long absences

  /// He leaves right after a reading, which with only the mark there comes once a minute.
  @Test(arguments: [299, 300])
  func afterALongBreakWhatFoldedComesOnceMore(seconds: Int) async {
    await bringOut(.question("push"), .question("merge"))
    await cards.hide()
    await cards.pass(.milliseconds(59_500))
    #expect(cards.state.mark?.count == 2)
    for isFirst in [true, false] {
      cards.leave()
      await cards.pass(.seconds(seconds))
      cards.comeBack()
      await cards.pass(.seconds(2))
      // Once, and never the hidden one.
      #expect(cards.position == (isFirst && seconds == 300 ? "1 of 1" : nil))
      #expect(cards.inSight == (isFirst && seconds == 300 ? "merge" : nil))
      await cards.pass(.seconds(118))
      #expect(cards.inSight == nil && cards.state.mark?.count == 2)
    }
  }

  @Test
  func theHourCountsOnlyWhileHeIsAtTheMac() async {
    await cards.ask(.question("push", life: .untilSeen), .question("merge"))
    await cards.pass(.seconds(50 * 60))
    cards.leave()
    await cards.pass(.seconds(20 * 60))
    cards.comeBack()
    // He was seen to be away a minute after he left, so nine minutes of the hour are left.
    await cards.pass(.seconds(8 * 60))
    #expect(cards.state.requests.map(\.phase) == [.folded, .folded])
    await cards.pass(.seconds(60))
    #expect(await cards.answers(1) == ["claude": [.ended(card: "push")]])
    #expect(cards.state.mark?.count == 1)
  }

  /// Nobody read him once nobody asked, so he may have been back for hours.
  @Test
  func whetherHeWasAwayIsForgottenOnceNobodyAsks() async {
    cards.leave()
    await cards.pass(.seconds(600))
    await cards.ask(.question("push"))
    await cards.pass(.seconds(10))
    #expect(await cards.flashes(1) == 1)
    await cards.takeBack("push")
    cards.comeBack()
    await cards.pass(.seconds(3600))
    await cards.ask(.question("merge", life: .untilSeen))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "merge" && cards.flashes == 1)
    // The hour counts again too.
    await cards.pass(.seconds(3599))
    #expect(await cards.answers(1) == ["claude": [.ended(card: "merge")]])
  }

  @Test
  func heIsReadOnlyAsOftenAsNeeded() async {
    await cards.pass(.seconds(600))
    #expect(cards.readings == 0)
    // At once and every quarter of a second while one waits to come out; only what changes is said.
    cards.isPlaceTaken = true
    await cards.ask(.question("push"))
    await cards.pass(.seconds(10))
    #expect(cards.readings == 37 && cards.readingsSaid == 1)
    cards.isPlaceTaken = false
    await cards.pass(.seconds(30))
    #expect(cards.state.mark?.count == 1)
    // Once a minute with only the mark.
    var before = cards.readings
    await cards.pass(.seconds(600))
    #expect(cards.readings - before == 10)
    // Every second while he is away.
    cards.leave()
    await cards.pass(.seconds(120))
    before = cards.readings
    await cards.pass(.seconds(60))
    #expect(cards.readings - before == 60)
    // Never once nothing is asked.
    await cards.takeBack("push")
    before = cards.readings
    await cards.pass(.seconds(600))
    #expect(cards.readings == before)
  }
}
