import ComposableArchitecture
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// Claude's question at the end of an answer: a card with its answers, and a click that goes back to its chat.
@MainActor
struct QuestionTests {
  let agents = AgentsHarness()

  // MARK: The card

  @Test
  func aQuestionBecomesACard() async throws {
    await agents.hear(.asks())
    let card = try #require(agents.cards.first)
    #expect(agents.cards.count == 1)
    #expect(card.sender == "Claude" && card.topic == "Fix the login tests" && card.place == "vortex")
    #expect(card.title == "Push two commits?" && card.text == "Tests are green.")
    #expect(card.buttons.map(\.id) == ["0", "1", "open"])
    #expect(card.buttons.map(\.kind) == [.main, .other, .open])
    #expect(card.buttons.prefix(2).map(\.title) == ["Push", "Not yet"])
    #expect(card.life == .untilSeen && !card.isProblem && !card.startsInMark && !card.isCalledFor)
  }

  @Test
  func aBlockingOneWaitsUntilAnswered() async {
    await agents.hear(.asks(isBlocking: true))
    #expect(agents.cards.map(\.life) == [.untilAnswered])
    // Asleep nobody there would hear the answer: it lives like any other.
    await agents.hear(.asleep)
    #expect(agents.cards.map(\.life) == [.untilSeen])
  }

  /// The box without an answer of Claude's own, and an answer without the box that ends with a question.
  @Test
  func withoutAnswersOnlyOpenIsThere() async {
    await agents.hear(.asks("Commit?", []), from: .test("a"))
    await agents.hear(.says("The tests pass. **Shall I push?**"), from: .test("b"))
    await agents.hear(.says("The tests pass."), from: .test("c"))
    #expect(agents.cards.map(\.title) == ["Commit?", "Shall I push?"])
    #expect(agents.cards.map { $0.buttons.map(\.id) } == [["open"], ["open"]])
  }

  @Test(arguments: [
    ("Done. Push it?", "Push it?"),
    ("**Shall I go on?**", "Shall I go on?"),
    ("Is it 2.1? Yes.", nil),
    ("- A?\n- B", nil),
    ("See https://x.y/?q=1", nil),
    ("Продовжити?", "Продовжити?"),
    ("Тести пройшли. Запушити `main`?\n\n", "Запушити main?"),
    ("## Next\n1. Is version 2.1 the [right one](https://x.y)?", "Is version 2.1 the right one?"),
    ("", nil),
  ])
  func theAskedSentence(text: String, sentence: String?) {
    #expect(text.askedSentence == sentence)
  }

  @Test(arguments: [
    ("Push `main` and open the **PR**?", "Push main and open the PR?"),
    ("**Push `main` now?**", "Push main now?"),
    ("Запушити **дві гілки** в `main`, **так**?", "Запушити дві гілки в main, так?"),
    // What is in backticks is meant letter for letter.
    ("Skip `src/**/x/**` and `a **b** c`?", "Skip src/**/x/** and a **b** c?"),
    ("See [the `docs`](https://x.y)?", "See [the docs](https://x.y)?"),
  ])
  func pairsOfMarksAreNotDrawn(text: String, drawn: String) {
    #expect(text.withoutPairsOfMarks == drawn)
  }

  /// Alone, in a path, in a sum or round nothing they aren't Markdown.
  @Test(arguments: [
    "Skip src/**/x/**?", "Skip **/build** and **build/**?", "Skip src/**a** and **b**/c?", "Skip **.a and **.b?",
    "Is it 2**3**4?", "Is it int** a, char** b?", "One ` or ** alone", "Put ` ` for _?", "М`яч і п`ять", "*a*, _b_ and ~~c~~",
  ])
  func otherMarksStay(text: String) {
    #expect(text.withoutPairsOfMarks == text)
  }

  @Test
  func aQuestionIsDrawnWithoutItsMarks() async {
    await agents.hear(.asks("Push `main`?", ["Yes, **now**", "Not `main`"]))
    #expect(agents.cards.map(\.title) == ["Push main?"])
    #expect(agents.cards.first?.buttons.prefix(2).map(\.title) == ["Yes, now", "Not main"])
    await agents.press("1", on: "a/question-1")
    await agents.reply(false)
    #expect(agents.answers.value == ["a 1 1"] && agents.cards.map(\.text) == ["Push main?"])
  }

  // MARK: The answer

  @Test
  func eachAnswerGoesToItsOwnChat() async throws {
    await agents.hear(.asks(number: 1), from: .test("a"))
    await agents.hear(.asks("Delete the branch?", ["Delete", "Keep"], number: 4), from: .test("b"))
    await agents.press("1", on: try #require(agents.cards.last?.id))
    // The card is gone before the chat has said a word.
    #expect(agents.cards.map(\.title) == ["Push two commits?"])
    await agents.reply(true)
    #expect(agents.answers.value == ["b 4 1"])
    #expect(agents.cards.map(\.title) == ["Push two commits?"])
  }

  /// It says so on a card of its own, as the shell keeps the answered one silent.
  @Test
  func notSentItComesBackAndSaysSo() async throws {
    await agents.hear(.asks())
    let question = try #require(agents.cards.first)
    await agents.press("0", on: question.id)
    #expect(agents.cards.isEmpty)
    await agents.reply(false)
    let card = try #require(agents.cards.first)
    #expect(card.id != question.id && card.title != question.title && card.text == "Push two commits?")
    #expect(card.buttons.map(\.id) == ["open"])
    // The answer came through after all.
    await agents.hear(.began)
    #expect(agents.cards.isEmpty)
  }

  /// The person writes in the chat as he clicks at the notch, or the chat goes on before it says that it took the
  /// answer: one message goes out at most, and nothing says that it didn't.
  @Test(arguments: [ChatEvent.Kind.wrote, .began])
  func aClickAndAMessageAtOnce(event: ChatEvent.Kind) async {
    await agents.hear(.asks())
    await agents.press("0", on: "a/question-1")
    await agents.hear(event)
    await agents.reply(false)
    #expect(agents.cards.isEmpty)
    // The other way round: the click comes when the question has just gone.
    await agents.hear(.asks("Push again?"))
    await agents.hear(.wrote)
    await agents.press("0", on: "a/question-2")
    #expect(agents.cards.isEmpty && agents.answers.value == ["a 1 0"])
  }

  // MARK: How long it lives

  @Test
  func writingInTheChatTakesItBack() async {
    await agents.hear(.asks(), from: .test("a"))
    await agents.hear(.asks(), from: .test("b"))
    await agents.hear(.wrote, from: .test("b"))
    #expect(agents.cards.map(\.id) == ["a/question-1"])
  }

  /// A timer or a background task woke the chat: nobody has answered.
  @Test
  func aWakeUpKeepsIt() async {
    await agents.hear(.asks())
    let card = agents.cards
    await agents.hear(.began)
    await agents.hear(.says("The build is ready."))
    #expect(agents.cards == card && !card.isEmpty)
  }

  /// It never comes out twice: the same card stands, whatever number the bridge knows the question by, and says what the
  /// box says now. Another question is another card, and so is the same one once the person has had his word.
  @Test
  func theSameQuestionAgainIsTheSameCard() async {
    await agents.hear(.asks(number: 1))
    await agents.hear(.began)
    await agents.hear(.asks(number: 2, recap: "The build has failed on the server."))
    #expect(agents.cards.map(\.id) == ["a/question-1"])
    #expect(agents.cards.map(\.text) == ["The build has failed on the server."])
    await agents.press("0", on: "a/question-1")
    await agents.reply(true)
    #expect(agents.answers.value == ["a 2 0"])

    await agents.hear(.asks(number: 3))
    #expect(agents.cards.map(\.id) == ["a/question-2"])
    await agents.hear(.asks("Delete the branch?", number: 4))
    #expect(agents.cards.map(\.id) == ["a/question-3"])
  }

  @Test
  func aStopTakesItBack() async {
    await agents.hear(.asks())
    await agents.hear(.began)
    await agents.hear(.stopped)
    #expect(agents.cards.isEmpty)
  }

  /// The Claude app stops the processes of quiet chats: the question is still there, but nobody takes the answer.
  @Test
  func asleepOnlyOpenIsLeft() async {
    await agents.hear(.asks())
    await agents.hear(.asleep)
    #expect(agents.cards.map(\.id) == ["a/question-1"])
    #expect(agents.cards.first?.buttons.map(\.id) == ["open"])
    // Awake again it still can't be answered, until Claude repeats it.
    await agents.hear(.opened)
    #expect(agents.cards.first?.buttons.map(\.id) == ["open"])
    await agents.hear(.asks(number: 1))
    #expect(agents.cards.first?.buttons.map(\.id) == ["0", "1", "open"])
  }

  @Test
  func closedItGoes() async {
    await agents.hear(.asks())
    await agents.hear(.closed)
    #expect(agents.cards.isEmpty)
  }

  // MARK: Its app

  /// The app in front shows one chat, most likely the one he wrote to last: only that one's question is before his eyes.
  @Test
  func onlyTheChatWrittenToLastCarriesItsApp() async {
    let claude = ClaudeFinder.appID
    await agents.hear(.asks(), from: .test("a"))
    // Alone there, it is the one.
    #expect(agents.cards.map(\.app) == [claude])
    await agents.hear(.asks(), from: .test("b"))
    await agents.hear(.asks(), from: .test("c", home: .app(.iTerm)))
    await agents.hear(.asks(), from: .test("d", home: .app(nil)))
    // Of two, as long as he has written to neither, nobody knows which.
    #expect(agents.cards.map(\.app) == [nil, nil, AppInfo.iTerm.bundleID, nil])
    await agents.hear(.wrote, from: .test("b"))
    await agents.hear(.asks(), from: .test("b"))
    #expect(agents.cards.map(\.app) == [nil, claude, AppInfo.iTerm.bundleID, nil])
    await agents.hear(.closed, from: .test("b"))
    #expect(agents.cards.map(\.app) == [claude, AppInfo.iTerm.bundleID, nil])
    // One that is open there and has said nothing yet may be the one as well.
    await agents.store.send(.openChatsFound([
      OpenChat(chat: .test("a"), status: .idle, isHeard: true), OpenChat(chat: .test("e"), status: .idle, isHeard: false),
    ]))
    #expect(agents.cards.map(\.app) == [nil, AppInfo.iTerm.bundleID, nil])
  }

  @Test
  func openLeadsToThatVeryChat() async {
    await agents.hear(.asks(isBlocking: true), from: .test("a"))
    await agents.hear(.asks(), from: .test("b", home: .app(.iTerm)))
    await agents.hear(.asks("?", []), from: .test("c", home: .app(nil)))
    #expect(agents.cards.last?.buttons.isEmpty == true)
    await agents.press("open", on: "a/question-1")
    // iTerm2 has quit meanwhile: it isn't started for a chat that has gone with it.
    await agents.press("open", on: "b/question-1")
    agents.running.setValue([.iTerm])
    await agents.hear(.asks("Delete the branch?"), from: .test("b", home: .app(.iTerm)))
    await agents.press("open", on: "b/question-2")
    await agents.store.finish()
    #expect(agents.opened.value == ["\(ClaudeFinder.appID) claude://resume?session=a", AppInfo.iTerm.bundleID])
    // What becomes of their cards the shell decides.
    #expect(agents.cards.map(\.id) == ["a/question-1", "b/question-2", "c/question-1"])
  }

  /// Hidden twice, or an hour old: it waits only in the chat, also when a wake-up repeats it.
  @Test
  func whatTheShellEndedStaysAway() async {
    await agents.hear(.asks(number: 1))
    await agents.store.send(.notch(.ended(card: "a/question-1")))
    #expect(agents.cards.isEmpty)
    await agents.hear(.began)
    await agents.hear(.asks(number: 2))
    #expect(agents.cards.isEmpty)
    await agents.hear(.wrote)
    await agents.hear(.asks(number: 3))
    #expect(agents.cards.map(\.id) == ["a/question-2"])
  }

  // MARK: The feature runs, or doesn't

  @Test
  func itListensWhileItRuns() async {
    let events = AsyncStream.makeStream(of: ChatEvent.self)
    let answers = AsyncStream.makeStream(of: NotchCardAnswer.self)
    let store = agents.store
    await store.send(.stopped)
    await agents.disconnects(true)
    store.dependencies.agentsBridge.events = { events.stream }
    store.dependencies.notchCardClient.answers = { feature in
      feature == AgentsFeature.id ? answers.stream : .finished
    }
    await store.send(.started)
    events.continuation.yield(ChatEvent(chat: .test(), kind: .asks()))
    await store.receive(\.heard)
    answers.continuation.yield(.pressed(card: "a/question-1", button: "0"))
    await store.receive(\.notch)
    await agents.reply(true)
    #expect(agents.answers.value == ["a 1 0"])

    await agents.hear(.asks("Delete the branch?"))
    await store.send(.stopped)
    #expect(store.state.cards[AgentsFeature.id] == nil && store.state.chats.isEmpty)
    await agents.finds(false)
    await agents.disconnects(true)
    await store.finish()
  }
}
