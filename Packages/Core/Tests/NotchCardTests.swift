import Testing

@testable import VortexCore

/// What the person did with a card or a line, on its way from the shell back to the feature that asked.
struct NotchCardTests {
  /// An answer arrives once, and only at the feature whose card it is.
  @Test
  func answersReachOnlyTheirFeature() async {
    let channel = NotchCardChannel()
    var claude = channel.answers(for: "claude").makeAsyncIterator()
    var timer = channel.answers(for: "timer").makeAsyncIterator()
    channel.send(.pressed(card: "push", button: "yes"), to: "claude")
    channel.send(.ended(card: "push"), to: "claude")
    channel.send(.lineEnded("done"), to: "timer")
    #expect(await claude.next() == .pressed(card: "push", button: "yes"))
    #expect(await claude.next() == .ended(card: "push"))
    #expect(await timer.next() == .lineEnded("done"))
  }

  @Test
  func everyListenerOfAFeatureHears() async {
    let channel = NotchCardChannel()
    var first = channel.answers(for: "claude").makeAsyncIterator()
    var second = channel.answers(for: "claude").makeAsyncIterator()
    channel.send(.lineOpened("done"), to: "claude")
    #expect(await first.next() == .lineOpened("done"))
    #expect(await second.next() == .lineOpened("done"))
  }

  /// A card has no rows and comes at its own time, unless its feature says otherwise.
  @Test
  func rowsAndACallAreOnlyWhereAFeatureAsksForThem() {
    let card = NotchCard(id: "push", sender: "Claude", title: "Push it?")
    #expect(card.rows.isEmpty && !card.isCalledFor)
    let chat = NotchCard.Row(id: "a", title: "vortex", note: "waits 3 min", opens: "push")
    let chats = NotchCard(id: "chats", sender: "Claude", title: "Chats", rows: [chat], isCalledFor: true)
    #expect(chats.rows.map(\.opens) == ["push"] && chats.isCalledFor)
    // One chooses from them, but for a row that says so.
    #expect(chat.isButton && !NotchCard.Row(id: "b", title: "vortex", isButton: false).isButton)
  }

  /// An answer nobody hears is gone: a feature that starts again must not take an old press for a new one.
  @Test
  func anAnswerNobodyHearsIsNotKept() async {
    let channel = NotchCardChannel()
    channel.send(.pressed(card: "push", button: "yes"), to: "claude")
    var answers = channel.answers(for: "claude").makeAsyncIterator()
    channel.send(.ended(card: "push"), to: "claude")
    #expect(await answers.next() == .ended(card: "push"))
  }
}
