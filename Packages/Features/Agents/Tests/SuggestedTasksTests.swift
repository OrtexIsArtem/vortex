import ComposableArchitecture
import Testing
import VortexCore

@testable import FeatureAgents

/// What Claude suggests to do in a chat of its own.
@MainActor
struct SuggestedTasksTests {
  let agents = AgentsHarness()

  /// A turn ends with the box and two suggestions.
  func suggest(_ tasks: [SuggestedTask] = [.tidyUp, .init(title: "Show the date", prompt: "")], number: Int? = 3) async {
    let question = Question(number: 3, title: "What next?", answers: ["Push"], isBlocking: false)
    await agents.hear(.ended(TurnEnd(isAnswer: true, question: question, text: "Ready.", runningAgents: 0, tasks: tasks, number: number)))
  }

  @Test
  func eachHasACardAfterTheQuestions() async {
    await suggest()
    let cards = agents.cards
    #expect(cards.map(\.id) == ["a/question-1", "a/task-2", "a/task-3"])
    #expect(cards.map(\.title) == ["What next?", "Tidy up", "Show the date"])
    #expect(cards[1].text == "Remove what nobody uses.\nFirst the widgets\nThen the settings" && cards[2].text == nil)
    #expect(cards.suffix(2).allSatisfy { $0.buttons.map(\.kind) == [.open, .main, .other] && $0.life == .untilSeen })
    // In the list the chat leads to what it asks.
    await agents.store.send(.chatsTapped)
    #expect(agents.cards.last?.rows.map(\.opens) == ["a/question-1"])
  }

  /// The app tells nobody of its own buttons, but Claude takes the same in words. They are the person's, so what the turn asked
  /// is over too.
  @Test(arguments: [0, 1])
  func aClickSaysItInTheChat(button: Int) async {
    await suggest()
    await agents.press("\(button)", on: "a/task-2")
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/task-3"])
    // Its turn may begin before the chat has said that it took them.
    if button == 1 { await agents.hear(.began) }
    await agents.reply(true)
    let words = OfferedTask(card: "", task: .tidyUp, number: 3).words
    #expect(agents.answers.value == ["a 3 " + words[button]] && agents.cards.isEmpty)
    #expect(words[0] != words[1] && words.allSatisfy { $0.contains("Tidy up") })
  }

  @Test
  func refusedItSaysSo() async {
    await suggest()
    await agents.press("0", on: "a/task-2")
    await agents.reply(false)
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/task-4", "a/task-3"])
    #expect(agents.cards[1].text == "Tidy up" && agents.cards[1].buttons.map(\.id) == ["open"])
    // They have reached it after all, held up by a hook of his own.
    for event in [ChatEvent.Kind.tookWords, .began] { await agents.hear(event) }
    #expect(agents.cards.isEmpty)
  }

  /// It holds nobody up: whatever comes next in the chat ends it.
  @Test(arguments: [ChatEvent.Kind.wrote, .began, .stopped, .says(), .asleep, .closed])
  func itGoesWithWhatComesNext(event: ChatEvent.Kind) async {
    await suggest()
    await agents.hear(event)
    #expect(!agents.cards.contains { $0.id.hasPrefix("a/task") })
  }

  /// The person has seen one of them.
  @Test
  func eachEndsAlone() async {
    await suggest()
    await agents.store.send(.notch(.ended(card: "a/task-2")))
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/task-3"])
  }

  /// A mod of before the numbers takes no words, and a title that hides something isn't what a click would say.
  @Test
  func withoutAnAnswerItLeadsToTheChat() async {
    await suggest(number: nil)
    #expect(agents.cards.suffix(2).allSatisfy { $0.buttons.map(\.id) == ["open"] })
    await suggest([.init(title: "Tidy\u{202E} up", prompt: "a")])
    #expect(agents.cards.last?.buttons.map(\.id) == ["open"])
  }

  /// All that comes from the mod is only data.
  @Test
  func whatTheModTells() {
    let tasks: [Any] = [["title": "Tidy up", "prompt": "a"], ["prompt": "b"], 7, ["title": String(repeating: "x", count: 300)]]
    guard case let .mod(.ends(turn))? = ChatBookTests.mod("end", ["reason": "answer", "text": "a", "tasks": tasks])?.event else {
      Issue.record("Not heard")
      return
    }
    #expect(turn.tasks == [])
    guard case let .mod(.ends(turn))? = ChatBookTests.mod("end", ["reason": "answer", "text": "a", "tasks": [tasks[0], tasks[1], tasks[3]]])?.event else {
      Issue.record("Not heard")
      return
    }
    #expect(turn.tasks.map(\.title) == ["Tidy up", String(repeating: "x", count: 200)] && turn.tasks.map(\.prompt) == ["a", ""])
  }
}

extension SuggestedTask {
  static let tidyUp = Self(title: "Tidy up", prompt: "Remove what nobody uses.\n\n- First the widgets\n- Then the settings\n- Then the docs")
}
