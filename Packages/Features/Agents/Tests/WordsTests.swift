import ComposableArchitecture
import Testing
import VortexCore

@testable import FeatureAgents

/// The person answers in his own words.
@MainActor
struct WordsTests {
  let agents = AgentsHarness()

  @Test
  func everyQuestionTakesHisWords() async {
    await agents.hear(.asks(takesWords: true), from: .test("a"))
    await agents.hear(.asks("Commit?", [], number: 2, takesWords: true), from: .test("b"))
    await agents.hear(.says("The tests pass. Shall I push?", number: 3), from: .test("c"))
    // An older mod takes none, nor does a chat asleep.
    await agents.hear(.asks(), from: .test("d"))
    await agents.hear(.asks(takesWords: true), from: .test("e"))
    await agents.hear(.asleep, from: .test("e"))
    #expect(agents.cards.map { $0.buttons.map(\.id) } == [
      ["0", "1", "write", "open"], ["write", "open"], ["write", "open"], ["0", "1", "open"], ["open"],
    ])
    let words = agents.cards.prefix(3).compactMap { $0.buttons.first { $0.kind == .write }?.title }
    // One more answer beside Claude's, or the only one there is.
    #expect(words[0] != words[1] && words[1] == words[2])
    await agents.hear(.asks(.test(7, .question("Which color?", count: 1), lines: [], options: [.init(title: "Red"), .init(title: "Blue")])), from: .test("f"))
    #expect(agents.cards.last?.rows.map(\.id) == ["0", "1"] && agents.cards.last?.buttons.map(\.id) == ["open", "write"])
    await agents.hear(.asks(.test(8)), from: .test("g"))
    #expect(agents.cards.last?.buttons.map(\.id) == ["deny", "allow", "open"])
  }

  /// One that the card can't show whole, or that hides something, only the chat shows as it is.
  @Test(arguments: ["Push\u{202E}?", String(repeating: "a", count: 600) + "?"])
  func aQuestionThatDoesntStandThereWholeTakesNone(title: String) async {
    await agents.hear(.asks(title, [], takesWords: true), from: .test("a"))
    await agents.hear(.says(title, number: 1), from: .test("b"))
    #expect(agents.cards.map { $0.buttons.map(\.id) } == [["open"], ["open"]])
  }

  @Test
  func theyGoToTheirOwnChat() async {
    await agents.hear(.asks(number: 1, takesWords: true), from: .test("a"))
    await agents.hear(.says("Shall I push?", number: 4), from: .test("b"))
    await agents.write("Так, але лише main", on: "b/question-1")
    #expect(agents.cards.map(\.id) == ["a/question-1"])
    // Its own turn begins before the chat has said that it took them.
    await agents.hear(.began, from: .test("b"))
    await agents.reply(true)
    #expect(agents.answers.value == ["b 4 Так, але лише main"] && agents.cards.map(\.id) == ["a/question-1"])
  }

  /// Also when a background task's turn began just before them, which the chat doesn't tell from its own.
  @Test(arguments: [false, true])
  func refusedTheyComeBack(aTurnBegan: Bool) async {
    await agents.hear(.asks(takesWords: true))
    await agents.write("Так", on: "a/question-1")
    if aTurnBegan { await agents.hear(.began) }
    await agents.reply(false)
    let card = agents.cards.first
    #expect(card?.id == "a/question-2" && card?.text == "Push two commits?" && card?.draft == "Так" && card?.buttons.map(\.id) == ["open"])
    // That turn ends without a question: his words are still there. Another question, or his word in the chat, ends them.
    await agents.hear(.began)
    await agents.hear(.says())
    #expect(agents.cards.map(\.draft) == ["Так"])
    await agents.hear(.wrote)
    #expect(agents.cards.isEmpty)
  }

  @Test
  func toAQuestionWithOptions() async {
    let request = Request.test(7, .question("Which color?", count: 1), lines: [], options: [.init(title: "Red"), .init(title: "Blue")])
    await agents.hear(.asks(request))
    await agents.write("Green", on: "a/wait-1")
    #expect(agents.cards.isEmpty)
    await agents.clock.advance(by: .seconds(2))
    await agents.store.receive(\.waitTimedOut)
    #expect(agents.decisions.value == ["7 words(\"Green\")"])
    #expect(agents.cards.map(\.id) == ["a/wait-2"] && agents.cards.map(\.draft) == ["Green"] && agents.cards.first?.text == "Which color?")
    await agents.hear(.goesOn)
    #expect(agents.cards.isEmpty)
  }

  /// The shell may still keep a card of before, for the words on it. So a chat that closes and is resumed under the same id
  /// asks on another one, and each does so after Vortex couldn't listen for a while.
  @Test
  func noCardComesTwice() async {
    await agents.hear(.asks(takesWords: true))
    await agents.hear(.closed)
    await agents.hear(.asks(takesWords: true))
    #expect(agents.cards.map(\.id) == ["a/question-2"])
    await agents.store.send(.connection(.listeningEnded))
    #expect(agents.cards.isEmpty)
    await agents.hear(.asks(.test(7)))
    #expect(agents.cards.map(\.id) == ["a/wait-3"])
  }

  /// A background task's turn asked nothing: what was asked before goes by its number now.
  @Test
  func aWakeUpGivesTheQuestionItsNumber() async {
    await agents.hear(.asks(number: 1, takesWords: true))
    await agents.hear(.began)
    await agents.hear(.says("The build is ready.", number: 2))
    #expect(agents.cards.map(\.id) == ["a/question-1"])
    await agents.write("Так", on: "a/question-1")
    await agents.reply(true)
    #expect(agents.answers.value == ["a 2 Так"])
  }
}
