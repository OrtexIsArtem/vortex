import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// News of the chats: a long task is done, or a turn ended with an error.
@MainActor
struct DoneTests {
  let agents = AgentsHarness()

  // MARK: Done

  /// Its name says which one, or its folder as long as it has none; under it what came of it, in a sentence.
  @Test
  func doneFromFiveMinutesOn() async throws {
    await agents.works(.seconds(299))
    #expect(agents.lines.isEmpty)
    await agents.works(.seconds(300), ends: .says(recap: "The tests are **green**. Nothing else changed."))
    let line = try #require(agents.lines.first)
    #expect(agents.lines.count == 1 && line.id == "done" && line.staysFor == .seconds(3) && line.priority == 1)
    #expect(line.title.contains("Fix the login tests") && line.text == "The tests are green.")
    #expect(agents.store.state.chats[id: "a"]?.finished?.duration == .seconds(300))
    await agents.hear(.wrote)
    await agents.works(.seconds(300), chat: .test(name: nil))
    #expect(agents.lines.first?.title.contains("vortex") == true && agents.lines.first?.text == nil)
  }

  /// An hour of its agents and a minute for the summary are one piece of work.
  @Test
  func itsAgentsAreItsWork() async {
    await agents.works(.seconds(59 * 60), ends: .says("Three agents work on it.", agents: 1))
    #expect(agents.lines.isEmpty)
    await agents.works(.seconds(60))
    #expect(agents.store.state.chats[id: "a"]?.finished?.duration == .seconds(3600))
  }

  /// The lid is closed over a chat that works: Claude slept as well.
  @Test
  func theMacsSleepIsNoWork() async {
    await agents.hear(.began)
    await agents.clock.advance(by: .seconds(600))
    agents.sleeps(.seconds(8 * 3600))
    await agents.clock.advance(by: .seconds(60))
    await agents.hear(.says())
    #expect(agents.store.state.chats[id: "a"]?.finished?.duration == .seconds(660))
  }

  @Test
  func aWakeUpIsNewWork() async {
    await agents.works(.seconds(600))
    await agents.store.send(.notch(.lineEnded("done")))
    await agents.clock.advance(by: .seconds(600))
    await agents.works(.seconds(30))
    #expect(agents.lines.isEmpty)
    await agents.works(.seconds(390))
    #expect(agents.store.state.chats[id: "a"]?.finished?.duration == .seconds(390))
  }

  /// It doesn't tell that Esc has stopped a turn: what the person writes there next has nothing to do with it.
  @Test
  func anOldTerminalsNextMessageIsNewWork() async {
    let old = Chat.test(home: .app(.iTerm), hasMod: false)
    await agents.hear(.began, from: old)
    await agents.clock.advance(by: .seconds(4 * 3600))
    await agents.hear(.wrote, from: old)
    await agents.works(.seconds(299), chat: old)
    #expect(agents.lines.isEmpty)
    // What he adds while a chat with the mod works belongs to that work.
    await agents.hear(.began, from: .test("new"))
    await agents.clock.advance(by: .seconds(299))
    await agents.hear(.wrote, from: .test("new"))
    await agents.works(.seconds(1), chat: .test("new"))
    #expect(agents.store.state.chats[id: "new"]?.finished?.duration == .seconds(300))
  }

  /// So does a task that Claude suggests, the news of this turn.
  @Test
  func aSuggestedTaskInsteadOfDone() async {
    await agents.works(.seconds(600), ends: .ended(TurnEnd(isAnswer: true, text: "Ready.", runningAgents: 0, tasks: [.tidyUp], number: 2)))
    #expect(agents.lines.isEmpty && agents.cards.map(\.id) == ["a/task-1"])
    // It still stands there, but the next turn's work is news of its own.
    await agents.works(.seconds(600))
    #expect(agents.lines.map(\.id) == ["done"] && agents.cards.map(\.id) == ["a/task-1"])
  }

  /// A question comes instead, whatever runs on. Nor is it done as the person stops it, as it breaks or goes to sleep.
  @Test
  func aQuestionInsteadOfDone() async {
    await agents.works(.seconds(600), ends: .asks())
    #expect(agents.lines.isEmpty && agents.cards.map(\.id) == ["a/question-1"])
    await agents.works(.seconds(600), ends: .says("Shall I go on?", agents: 2))
    #expect(agents.lines.isEmpty && agents.cards.map(\.id) == ["a/question-2"])
    for event in [ChatEvent.Kind.stopped, .failed(.limit), .asleep] {
      await agents.works(.seconds(600), ends: event)
      await agents.hear(.says())
      #expect(!agents.lines.contains { $0.id == "done" })
    }
  }

  @Test
  func severalAreOneLine() async {
    for chat in ["a", "b", "c", "a"] {
      await agents.works(.seconds(300), chat: .test(chat))
    }
    #expect(agents.lines.count == 1 && agents.lines.first?.title.contains("3") == true)
    #expect(agents.lines.first?.app == nil && agents.lines.first?.text == nil)
    await agents.store.send(.notch(.lineEnded("done")))
    #expect(agents.lines.isEmpty)
    await agents.works(.seconds(300), chat: .test("b", name: "Second"))
    #expect(agents.lines.first?.title.contains("Second") == true)
  }

  @Test
  func writtenToMeanwhileItDoesntCount() async {
    for chat in ["a", "b", "c"] {
      await agents.works(.seconds(300), chat: .test(chat, name: chat.uppercased()))
    }
    await agents.hear(.wrote, from: .test("a"))
    await agents.hear(.closed, from: .test("b"))
    #expect(agents.lines.first?.title.contains("C") == true && agents.lines.first?.app == nil)
    await agents.hear(.wrote, from: .test("c"))
    #expect(agents.lines.isEmpty)
  }

  @Test
  func oneMinuteOrTen() async {
    for (tasks, time) in [(AgentsSettings.FinishedTasks.over1Minute, 60), (.over10Minutes, 600)] {
      agents.set { $0.finishedTasks = tasks }
      await agents.hear(.wrote)
      await agents.works(.seconds(time - 1))
      #expect(agents.lines.isEmpty)
      await agents.works(.seconds(time))
      #expect(agents.lines.map(\.id) == ["done"])
    }
  }

  /// What was finished while the notch told nothing doesn't come out later.
  @Test
  func anyAndNever() async {
    agents.set { $0.finishedTasks = .never }
    await agents.works(.seconds(3600))
    agents.set { $0.finishedTasks = .any }
    await agents.hear(.named)
    #expect(agents.lines.isEmpty)
    await agents.works(.seconds(2))
    #expect(agents.lines.map(\.id) == ["done"])
  }

  @Test
  func openedItLeadsToItsChat() async {
    await agents.works(.seconds(300), chat: .test("b"))
    await agents.store.send(.notch(.lineOpened("done")))
    await agents.store.send(.notch(.lineEnded("done")))
    await agents.store.finish()
    #expect(agents.opened.value == ["\(ClaudeFinder.appID) claude://resume?session=b"] && agents.lines.isEmpty)
  }

  // MARK: Errors

  @Test
  func anErrorSaysWhatToDo() async {
    for (index, failure) in [Failure.overloaded, .signIn, .payment, .other].enumerated() {
      await agents.hear(.failed(failure), from: .test("\(index)"))
      // Told twice it is one error.
      await agents.hear(.failed(failure), from: .test("\(index)"))
    }
    #expect(agents.lines.map(\.id) == (0..<4).map { "\($0)/failed-1" })
    #expect(Set(agents.lines.map(\.title)).count == 4 && agents.cards.isEmpty)
    #expect(agents.lines.allSatisfy { $0.staysFor == .seconds(10) && $0.priority == 3 })
    #expect(agents.lines.allSatisfy { $0.text == "Fix the login tests" })
  }

  /// The line passed: the mark stays, unless he opened it, or its app was in front and showed the error itself.
  @Test
  func itsMarkStaysUnlessOpenedOrSeen() async {
    await agents.hear(.failed(.overloaded), from: .test("a"))
    let title = agents.lines.first?.title
    await agents.passes("a/failed-1")
    #expect(agents.lines.isEmpty)
    let card = agents.cards.first
    #expect(card?.id == "a/failed-1" && card?.title == title && card?.buttons.map(\.id) == ["open"])
    #expect(card?.isProblem == true && card?.startsInMark == true && card?.life == .untilSeen)
    await agents.press("open", on: "a/failed-1")
    await agents.store.send(.notch(.ended(card: "a/failed-1")))
    #expect(agents.cards.isEmpty)

    await agents.hear(.failed(.overloaded), from: .test("b"))
    await agents.store.send(.notch(.lineOpened("b/failed-1")))
    await agents.store.send(.notch(.lineEnded("b/failed-1")))
    #expect(agents.lines.isEmpty && agents.cards.isEmpty)

    // Claude is in front, and shows the chat he wrote to last.
    await agents.hear(.wrote, from: .test("b"))
    await agents.hear(.failed(.overloaded), from: .test("b"))
    #expect(agents.lines.first?.app == ClaudeFinder.appID)
    await agents.passes("b/failed-2", isSeen: true)
    #expect(agents.lines.isEmpty && agents.cards.isEmpty)
    await agents.hear(.failed(.overloaded), from: .test("c"))
    await agents.passes("c/failed-1")
    #expect(agents.cards.map(\.id) == ["c/failed-1"])
    await agents.store.finish()
    #expect(agents.opened.value.map { $0.suffix(1) } == ["a", "b"])
  }

  /// Whichever of its messages comes first: one may get lost.
  @Test(arguments: [ChatEvent.Kind.wrote, .began, .says(), .closed])
  func anErrorGoesAsTheChatGoesOn(event: ChatEvent.Kind) async {
    await agents.hear(.failed(.overloaded), from: .test("a"))
    await agents.hear(.failed(.overloaded), from: .test("b"))
    await agents.passes("b/failed-1")
    #expect(agents.lines.map(\.id) == ["a/failed-1"] && agents.cards.map(\.id) == ["b/failed-1"])
    await agents.hear(event, from: .test("a"))
    await agents.hear(event, from: .test("b"))
    #expect(agents.lines.isEmpty && agents.cards.isEmpty)
    // The next one is news again.
    await agents.hear(.failed(.overloaded), from: .test("b"))
    #expect(agents.lines.count == 1)
  }
}
