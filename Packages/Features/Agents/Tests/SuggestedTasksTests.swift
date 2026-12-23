import ComposableArchitecture
import Testing
import VortexCore

@testable import FeatureAgents

/// What Claude suggests to do in a chat of its own.
@MainActor
struct SuggestedTasksTests {
  let agents = AgentsHarness()

  /// A turn ends with the box and two suggestions.
  func suggest(_ tasks: [SuggestedTask] = [.tidyUp, .init(number: 2, title: "Show the date", prompt: "")]) async {
    let question = Question(number: 3, title: "What next?", answers: ["Push"], isBlocking: false)
    await agents.hear(.ended(TurnEnd(isAnswer: true, question: question, text: "Ready.", runningAgents: 0, tasks: tasks, number: 3)))
  }

  let words = OfferedTask(card: "", task: .tidyUp).words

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
  /// is over too, but not the other task.
  @Test(arguments: [0, 1])
  func aClickSaysItInTheChat(button: Int) async {
    await suggest()
    await agents.press("\(button)", on: "a/task-2")
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/task-3"])
    // Its turn may begin before the chat has said that it took them.
    if button == 1 { await agents.hear(.began) }
    await agents.reply(true)
    #expect(agents.answers.value == ["a 1 " + words[button]] && agents.cards.map(\.id) == ["a/task-3"])
    #expect(words[0] != words[1] && words.allSatisfy { $0.contains("Tidy up") })
  }

  /// He answers the question, and then the task while Claude already works on that: the app keeps its own card for as long.
  @Test
  func whatTheChatGoesOnWithLeavesIt() async {
    await suggest()
    await agents.press("0", on: "a/question-1")
    #expect(agents.cards.map(\.id) == ["a/task-2", "a/task-3"])
    await agents.hear(.began)
    await agents.reply(true)
    await agents.press("0", on: "a/task-2")
    await agents.reply(true)
    #expect(agents.answers.value == ["a 3 0", "a 1 " + words[0]] && agents.cards.map(\.id) == ["a/task-3"])
    for event in [ChatEvent.Kind.says(), .began, .stopped] { await agents.hear(event) }
    #expect(agents.cards.map(\.id) == ["a/task-3"])
    // A later turn has suggestions of its own.
    await suggest([.init(number: 5, title: "Third", prompt: "")])
    #expect(agents.cards.map(\.title) == ["What next?", "Third"])
  }

  @Test
  func refusedItSaysSo() async {
    await suggest()
    await agents.press("0", on: "a/task-2")
    await agents.reply(false)
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/task-4", "a/task-3"])
    #expect(agents.cards[1].text == "Tidy up" && agents.cards[1].buttons.map(\.id) == ["open"])
    // They have reached it after all, held up by a hook of his own.
    for event in [ChatEvent.Kind.took(1), .began] { await agents.hear(event) }
    #expect(agents.cards.map(\.id) == ["a/task-3"])
  }

  /// The chat didn't take either answer in time, and then it has one of them: the other's card still says so.
  @Test
  func aLateYesIsForItsOwnAnswer() async {
    await suggest([.tidyUp])
    await agents.press("0", on: "a/task-2")
    await agents.reply(false)
    await agents.press("0", on: "a/question-1")
    await agents.reply(false)
    #expect(agents.cards.map(\.id) == ["a/question-4", "a/task-3"])
    for event in [ChatEvent.Kind.took(3), .began] { await agents.hear(event) }
    #expect(agents.cards.map(\.id) == ["a/task-3"])
  }

  /// His own words may be about it.
  @Test(arguments: [ChatEvent.Kind.wrote, .closed])
  func itGoesWithHisWords(event: ChatEvent.Kind) async {
    await suggest()
    await agents.hear(event)
    #expect(agents.cards.isEmpty)
  }

  /// Nobody there would hear the answer, but the app still shows it.
  @Test
  func asleepItOnlyLeadsToTheChat() async {
    await suggest()
    await agents.hear(.asleep)
    #expect(agents.cards.map(\.title) == ["What next?", "Tidy up", "Show the date"] && agents.cards.allSatisfy { $0.buttons.map(\.id) == ["open"] })
  }

  /// The person has seen one of them.
  @Test
  func eachEndsAlone() async {
    await suggest()
    await agents.store.send(.notch(.ended(card: "a/task-2")))
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/task-3"])
  }

  /// It isn't what a click would say.
  @Test
  func aTitleThatHidesSomethingLeadsToTheChat() async {
    await suggest([.init(number: 1, title: "Tidy\u{202E} up", prompt: "a")])
    #expect(agents.cards.last?.buttons.map(\.id) == ["open"])
  }

  /// All that comes from the mod is only data.
  @Test
  func whatTheModTells() {
    func tasks(_ told: [Any]) -> [SuggestedTask]? {
      guard case let .mod(.ends(turn))? = ChatBookTests.mod("end", ["reason": "answer", "text": "a", "tasks": told])?.event else { return nil }
      return turn.tasks
    }
    let long = String(repeating: "x", count: 300)
    #expect(tasks([["number": 1, "title": "a", "prompt": "b"], ["number": 2, "prompt": "b"], ["title": "a"], ["number": 4, "title": long]])
      == [.init(number: 1, title: "a", prompt: "b"), .init(number: 4, title: String(long.prefix(200)), prompt: "")])
    #expect(tasks([["number": 1, "title": "a"], 7]) == [])
  }
}

extension SuggestedTask {
  static let tidyUp = Self(number: 1, title: "Tidy up", prompt: "Remove what nobody uses.\n\n- First the widgets\n- Then the settings\n- Then the docs")
}
