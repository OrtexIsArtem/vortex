import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// Lines of news at the closed notch: one at a time, never beside a card. The time limit only stops a hang, as in
/// NotchCardsTests.
@MainActor
@Suite(.timeLimit(.minutes(10)))
struct NotchLinesTests {
  let cards = CardsHarness()

  /// Nothing holds it back: it comes at once, without a card's first second.
  @Test
  func aLineStaysItsTimeAndSaysItEnded() async {
    await cards.tell(.news("done", staysFor: .seconds(3)))
    #expect(cards.line == "done")
    await cards.pass(.milliseconds(2_999))
    #expect(cards.line == "done" && cards.state.mark == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.line == nil)
    #expect(await cards.answers(1) == ["claude": [.lineEnded("done")]])
    #expect(await cards.panel(2) == ["present", "dismiss"])
    // The same words never come twice, though its feature still has it.
    await cards.tell(.news("done", staysFor: .seconds(3)))
    await cards.pass(.seconds(60))
    #expect(cards.line == nil)
    #expect(await cards.panel(2) == ["present", "dismiss"])
  }

  @Test
  func thePointerHoldsALine() async {
    await cards.tell(.news("done", staysFor: .seconds(3)))
    await cards.pass(.seconds(1))
    await cards.pointer(isInside: true)
    await cards.pass(.seconds(600))
    #expect(cards.line == "done")
    await cards.pointer(isInside: false)
    // Two of its three seconds are left.
    await cards.pass(.milliseconds(1_900))
    #expect(cards.line == "done")
    await cards.pointer(isInside: true)
    await cards.pointer(isInside: false)
    // A tenth is left, so it has one second more.
    await cards.pass(.milliseconds(999))
    #expect(cards.line == "done")
    await cards.pass(.milliseconds(1))
    #expect(cards.line == nil)
  }

  @Test
  func aClickOpensIt() async {
    await cards.tell(.news("done"), .news("limit", priority: 1))
    #expect(cards.line == "limit")
    // The line is a moment behind: a click on one that isn't out does nothing.
    await cards.click("done")
    #expect(cards.line == "limit")
    await cards.click("limit")
    #expect(await cards.answers(2) == ["claude": [.lineOpened("limit"), .lineEnded("limit")]])
    #expect(cards.line == "done")
  }

  @Test
  func aCardTakesItsPlaceAtOnce() async {
    await cards.tell(.news("done", staysFor: .seconds(10)))
    await cards.ask(.question("push"))
    await cards.pass(.milliseconds(999))
    #expect(cards.line == "done")
    await cards.pass(.milliseconds(1))
    #expect(cards.line == nil && cards.inSight == "push")
    #expect(await cards.answers(1) == ["claude": [.lineEnded("done")]])
    #expect(await cards.panel(2) == ["present", "present"])
    // One that comes meanwhile waits until the card has gone.
    await cards.touch()
    await cards.tell(.news("limit"))
    await cards.pass(.milliseconds(19_999))
    #expect(cards.line == nil)
    await cards.pass(.milliseconds(1))
    #expect(cards.line == "limit" && cards.inSight == nil)
    // Also one called back from the mark takes its place.
    await cards.send(.markPressed)
    #expect(cards.line == nil && cards.inSight == "push")
  }

  @Test
  func linesGoByPriorityThenByAge() async {
    cards.isPlaceTaken = true
    await cards.tell(.news("done", priority: 1), .news("tests", priority: 1), from: "claude")
    await cards.tell(.news("limit", priority: 2), from: "keys")
    await cards.tell(.news("threshold"), from: "claude")
    // One rewritten while it waits keeps its place.
    await cards.tell(.news("done", title: "Done: 2 chats", priority: 1), from: "claude")
    cards.isPlaceTaken = false
    var seen: [String] = []
    while seen.count < 4, !Task.isCancelled {
      await cards.pass(.milliseconds(250))
      if let line = cards.line, line != seen.last { seen.append(line) }
    }
    #expect(seen == ["limit", "done", "tests", "threshold"])
    // The panel is told of each.
    #expect(await cards.panel(4) == ["present", "present", "present", "present"])
  }

  @Test
  func aLineWaitsTwoMinutesAtMostNotCountingTimeAway() async {
    cards.isPlaceTaken = true
    await cards.tell(.news("done"))
    await cards.pass(.seconds(50))
    // He leaves, which shows a minute later: ten seconds of the two minutes are left then.
    cards.leave()
    await cards.pass(.seconds(600))
    #expect(cards.line == nil && cards.state.news.count { !$0.isOver } == 1)
    cards.comeBack()
    await cards.pass(.milliseconds(10_900))
    #expect(cards.state.news.count { !$0.isOver } == 1)
    await cards.pass(.milliseconds(100))
    #expect(await cards.answers(1) == ["claude": [.lineEnded("done")]])
    cards.isPlaceTaken = false
    await cards.pass(.seconds(10))
    #expect(cards.line == nil)
    #expect(await cards.panel(0).isEmpty)
  }

  /// Everything a card waits for but typing, as a line asks for nothing.
  @Test(arguments: [Hold.vortexOpen, .alarm, .away, .typing, .placeTaken])
  func whatHoldsALineBack(hold: Hold) async {
    switch hold {
    case .itsApp: break
    case .vortexOpen: await cards.send(.vortexOpenChanged(true))
    case .alarm: await cards.send(.alarmChanged(isUnseen: true))
    case .away:
      cards.leave()
      await cards.pass(.seconds(60))
    case .typing: cards.startTyping()
    case .placeTaken: cards.isPlaceTaken = true
    }
    await cards.tell(.news("done", staysFor: .seconds(60)))
    await cards.pass(.seconds(10))
    #expect(cards.line == (hold == .typing ? "done" : nil))
    #expect(cards.state.mark == nil && cards.flashes == 0)
    await cards.send(.vortexOpenChanged(false), .alarmChanged(isUnseen: false))
    cards.comeBack()
    cards.isPlaceTaken = false
    await cards.pass(.seconds(2))
    #expect(cards.line == "done")
  }

  @Test
  func itsAppInFrontDropsALine() async {
    await cards.send(.frontAppChanged("claude"))
    await cards.tell(.news("done", app: "claude"))
    #expect(cards.line == nil)
    #expect(await cards.answers(1) == ["claude": [.lineEnded("done", isSeen: true)]])
    // One of another app shows, until that app comes forward.
    await cards.tell(.news("built", app: "xcode"))
    #expect(cards.line == "built")
    await cards.send(.frontAppChanged("xcode"))
    #expect(cards.line == nil)
    #expect(await cards.answers(2) == ["claude": [.lineEnded("done", isSeen: true), .lineEnded("built", isSeen: true)]])
  }

  /// Vortex's window or an alarm takes the notch: the line was out, so it has been.
  @Test(arguments: [false, true])
  func whatTakesTheNotchEndsALine(isAlarm: Bool) async {
    await cards.tell(.news("done", staysFor: .seconds(10)))
    await cards.send(isAlarm ? .alarmChanged(isUnseen: true) : .vortexOpenChanged(true))
    #expect(cards.line == nil)
    #expect(await cards.answers(1) == ["claude": [.lineEnded("done")]])
  }

  /// Three chats are done one after the other: one line says so.
  @Test
  func aLineRewrittenBeforeItShowsComesOnceWithTheNewText() async {
    cards.isPlaceTaken = true
    await cards.tell(.news("done", title: "Done: Fix login"))
    await cards.pass(.seconds(70))
    await cards.tell(.news("done", title: "Done: 2 chats"))
    // Its two minutes start over.
    await cards.pass(.seconds(70))
    cards.isPlaceTaken = false
    await cards.pass(.milliseconds(250))
    #expect(cards.state.line?.title == "Done: 2 chats")
    // On its way it takes new words too, and its time starts over.
    await cards.pass(.milliseconds(2_900))
    await cards.tell(.news("done", title: "Done: 3 chats"))
    await cards.pass(.milliseconds(2_900))
    #expect(cards.state.line?.title == "Done: 3 chats")
    await cards.pass(.milliseconds(100))
    #expect(cards.line == nil)
    #expect(await cards.panel(2) == ["present", "dismiss"])
    #expect(await cards.answers(1) == ["claude": [.lineEnded("done")]])
  }

  @Test
  func aLineRewrittenAfterItEndedShowsAgain() async {
    await cards.tell(.news("limit", title: "72% used"))
    await cards.pass(.seconds(3))
    #expect(cards.line == nil)
    cards.isPlaceTaken = true
    await cards.tell(.news("done"))
    await cards.tell(.news("limit", title: "91% used"))
    cards.isPlaceTaken = false
    // It is news again, so it comes after what has waited longer.
    await cards.pass(.milliseconds(250))
    #expect(cards.line == "done")
    await cards.pass(.seconds(3))
    #expect(cards.state.line?.title == "91% used")
  }

  @Test
  func aLineTakenBackNeverShows() async {
    cards.isPlaceTaken = true
    await cards.tell(.news("done"))
    await cards.takeBackLine("done")
    cards.isPlaceTaken = false
    await cards.pass(.seconds(10))
    #expect(cards.line == nil && cards.state.news.isEmpty)
    // One that shows goes at once. Its feature took both back itself, so it hears nothing.
    await cards.tell(.news("limit"))
    #expect(cards.line == "limit")
    await cards.takeBackLine("limit")
    #expect(cards.line == nil)
    #expect(await cards.panel(2) == ["present", "dismiss"])
    #expect(await cards.answers(0).isEmpty)
    // Nothing is read any more.
    let readings = cards.readings
    await cards.pass(.seconds(600))
    #expect(cards.readings == readings)
  }
}
