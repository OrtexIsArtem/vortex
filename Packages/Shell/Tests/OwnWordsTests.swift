import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// The person answers in his own words on the card: what he has written is never lost, and goes to no other question.
@MainActor
@Suite(.timeLimit(.minutes(10)))
struct OwnWordsTests {
  let cards = CardsHarness()

  private func bringOut(_ requests: NotchCard...) async {
    for request in requests { await cards.ask(request) }
    await cards.pass(.seconds(1.5))
  }
  private func type(_ text: String, on card: String = "push") async { await cards.send(.typed(.init(feature: "claude", card: card), text)) }
  private func draft(_ card: String = "push") -> String? { cards.state.requests[id: .init(feature: "claude", card: card)]?.draft }
  /// Opens the line and lets the half second pass.
  private func write(_ text: String) async {
    await cards.press("write")
    await cards.pass(.milliseconds(500))
    await type(text)
  }

  @Test func theWordOpensALineAndReturnSendsWhatStandsThere() async {
    await bringOut(.words("push"))
    await cards.press("write")
    #expect(cards.state.isWriting && cards.inSight == "push")
    await cards.pass(.milliseconds(500))
    await type(" Так, але лише main \n")
    await cards.press("write")
    #expect(await cards.answers(1) == ["claude": [.wrote(card: "push", text: "Так, але лише main")]])
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  @Test func theSecondOfTwoQuickClicksSendsNoDraft() async {
    await bringOut(.words("push"))
    await write("так")
    await cards.send(.writingEnded)
    await cards.pass(.milliseconds(500))
    await cards.press("write")
    await cards.pass(.milliseconds(499))
    await cards.press("write")
    #expect(cards.state.isWriting)
    await cards.pass(.milliseconds(1))
    await cards.press("write")
    #expect(await cards.answers(1) == ["claude": [.wrote(card: "push", text: "так")]])
  }

  @Test(arguments: ["", "  ", "\n\t "]) func nothingIsNotSent(text: String) async {
    await bringOut(.words("push"))
    await write(text)
    await cards.press("write")
    #expect(cards.state.isWriting && cards.inSight == "push")
  }

  @Test func theCardStaysAsLongAsHeWrites() async {
    await bringOut(.words("push"))
    await write("так")
    await cards.pass(.seconds(600))
    #expect(cards.state.isWriting && cards.inSight == "push")
    await cards.send(.writingEnded)
    await cards.pass(.milliseconds(19_999))
    #expect(cards.inSight == "push")
    await cards.pass(.milliseconds(1))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1 && draft() == "так")
    await cards.send(.markPressed)
    #expect(cards.inSight == "push" && !cards.state.isWriting && draft() == "так")
  }

  @Test func wordsStayWithTheirRequest() async {
    await bringOut(.words("push"), .words("merge"))
    await write("для пуша")
    await cards.send(.nextPressed)
    #expect(cards.inSight == "merge" && !cards.state.isWriting && draft("merge") == "")
    await cards.pass(.seconds(1))
    await cards.press("write")
    await cards.pass(.milliseconds(500))
    await cards.press("write")
    #expect(cards.inSight == "merge" && cards.state.isWriting)
    await type("для merge", on: "merge")
    await cards.press("write")
    #expect(await cards.answers(1) == ["claude": [.wrote(card: "merge", text: "для merge")]])
    #expect(cards.inSight == "push" && !cards.state.isWriting && draft() == "для пуша")
  }

  @Test func anotherRequestJoinsAndDisturbsNothing() async {
    await bringOut(.words("push"))
    await write("так")
    await bringOut(.words("merge"))
    #expect(cards.position == "1 of 2" && cards.state.isWriting && draft() == "так")
  }

  /// Other words around the line change nothing in it. Once its feature takes none any more, as with a chat that fell
  /// asleep, they are there to copy.
  @Test func aRequestThatChangesLeavesHisWordsAlone() async {
    await bringOut(.words("push"))
    await write("так")
    var card = NotchCard.words("push")
    card.text = "The docs are ready too"
    await cards.ask(card)
    #expect(cards.state.isWriting && !cards.state.isDeaf && draft() == "так")
    card.buttons.removeAll { $0.kind != .open }
    await cards.ask(card)
    #expect(cards.state.isWriting && cards.state.isDeaf && !cards.state.isOver)
    await cards.pass(.milliseconds(500))
    await cards.press("write")
    #expect(cards.inSight == "push" && draft() == "так")
    await cards.send(.copyPressed(.init(feature: "claude", card: "push")))
    #expect(await cards.copies(1) == ["так"])
    #expect(await cards.answers(0).isEmpty)
  }

  /// Taken back and written again it may ask something else: his words were for the question he had read.
  @Test func writtenAnewUnderItsIdItHasNoWords() async {
    await bringOut(.words("push"))
    await write("так")
    await cards.send(.writingEnded)
    await cards.takeBack("push")
    #expect(cards.state.isOver)
    await bringOut(.words("push"))
    #expect(cards.inSight == "push" && !cards.state.isOver && draft() == "" && cards.state.requests.count == 1)
  }

  /// An old question lives by his words alone. He clears the line to write anew: his next letters must not go to the app in
  /// front, whether the hour has passed by then or passes as he thinks.
  @Test(arguments: [59, 120]) func theHourTakesNoCardThatIsOut(minutes: Int) async {
    await bringOut(.words("push", life: .untilSeen))
    await write("так")
    await cards.send(.writingEnded)
    await cards.pass(.seconds(minutes * 60))
    await cards.send(.markPressed)
    await cards.pass(.seconds(1))
    await write("")
    await cards.pass(.seconds(120))
    #expect(cards.inSight == "push" && cards.state.isWriting)
    // He may go back to the answers too. Once the card folds it is over.
    await cards.send(.writingEnded)
    await cards.pass(.seconds(19))
    #expect(cards.inSight == "push")
    await cards.pass(.seconds(1))
    #expect(cards.inSight == nil && cards.state.mark == nil)
    #expect(await cards.answers(1) == ["claude": [.ended(card: "push")]])
  }

  @Test func anAlarmTakesNoCardFromOneWhoWrites() async {
    await bringOut(.words("push"))
    await write("так")
    await cards.send(.alarmChanged(isUnseen: true))
    await cards.pass(.seconds(5))
    #expect(cards.state.isWriting && cards.inSight == "push")
  }

  @Test func vortexOpeningPutsTheCardAwayWithItsDraft() async {
    await bringOut(.words("push"))
    await write("так")
    await cards.send(.vortexOpenChanged(true))
    #expect(cards.inSight == nil && draft() == "так")
    await cards.send(.vortexOpenChanged(false))
    await cards.pass(.seconds(1))
    #expect(cards.inSight == "push" && !cards.state.isWriting && draft() == "так")
  }

  @Test func oneTakenBackWhileHeWritesKeepsHisWordsInSight() async {
    await bringOut(.words("push"), .words("merge"))
    await write("так")
    await cards.takeBack("push")
    #expect(cards.inSight == "push" && cards.state.isOver && cards.state.isWriting && draft() == "так")
    await cards.press("write")
    await cards.pass(.seconds(60))
    #expect(cards.inSight == "push" && cards.position == "1 of 2")
    await cards.send(.writingEnded)
    // Only he ends it: by a copy, or Hide.
    #expect(cards.inSight == "push" && cards.state.isOver && draft() == "так")
    await cards.pass(.milliseconds(499))
    await cards.send(.copyPressed(.init(feature: "claude", card: "push")))
    await cards.pass(.milliseconds(1))
    await cards.pointer(isInside: true)
    await cards.pass(.milliseconds(300))
    await cards.send(.copyPressed(.init(feature: "claude", card: "push")))
    #expect(await cards.copies(1) == ["так"])
    #expect(cards.inSight == "push")
    await cards.pointer(isInside: false)
    #expect(cards.inSight == "merge" && cards.position == "1 of 1" && draft() == nil)
  }

  /// The chat has asked something else while his words lay in the mark: they light no mark, and come beside the next card.
  /// He ends it by Hide or by a copy, also without the pointer on the card, as VoiceOver does.
  @Test(arguments: [false, true]) func wordsWhoseQuestionEndedWaitForTheNextCard(isCopied: Bool) async {
    await bringOut(.words("push"))
    await write("так")
    await cards.send(.writingEnded)
    await cards.pass(.seconds(20))
    #expect(cards.state.mark?.count == 1)
    await cards.takeBack("push")
    #expect(cards.state.mark == nil && draft() == "так")
    await cards.pass(.seconds(2 * 3600))
    await bringOut(.words("merge"))
    #expect(cards.inSight == "merge" && cards.position == "2 of 2" && !cards.state.isOver)
    // Unseen they come again.
    await cards.pass(.untilItFolds)
    #expect(cards.state.mark?.count == 1)
    await cards.send(.markPressed)
    #expect(cards.inSight == "merge" && cards.position == "2 of 2")
    await cards.pass(.seconds(1))
    await cards.send(.previousPressed)
    #expect(cards.inSight == "push" && cards.state.isOver && draft() == "так")
    await cards.pass(.milliseconds(500))
    await cards.press("write")
    await cards.press("yes")
    #expect(!cards.state.isWriting && cards.inSight == "push")
    if isCopied { await cards.send(.copyPressed(.init(feature: "claude", card: "push"))) } else { await cards.hide() }
    #expect(cards.inSight == "merge" && cards.position == "1 of 1" && draft() == nil)
    #expect(await cards.copies(isCopied ? 1 : 0) == (isCopied ? ["так"] : []))
    #expect(await cards.answers(0).isEmpty)
  }

  /// They never come into sight by themselves: what still waits comes first, and with nothing else left the card goes.
  @Test(arguments: [false, true]) func whatStillWaitsComesBeforeOldWords(isAnswered: Bool) async {
    await bringOut(.words("push"))
    await write("так")
    await cards.send(.writingEnded)
    await cards.pass(.seconds(20))
    await cards.takeBack("push")
    await bringOut(.words("merge"), .words("deploy"))
    #expect(cards.inSight == "merge" && cards.position == "2 of 3")
    for next in ["deploy", nil] {
      if isAnswered { await cards.press("yes") } else { await cards.hide() }
      #expect(cards.inSight == next)
      await cards.pass(.seconds(1))
    }
    #expect(cards.state.mark?.count == (isAnswered ? nil : 2) && draft() == "так")
    await bringOut(.words("later"))
    #expect(cards.inSight == "later" && cards.position == "2 of 2")
  }

  /// Sent words leave nothing behind, nor do words he has given up for a proposed answer.
  @Test(arguments: ["write", "yes"]) func anAnswerTakesTheWordsAlong(button: String) async {
    await bringOut(.words("push"))
    await write("так")
    if button == "yes" {
      await cards.send(.writingEnded)
      await cards.pass(.milliseconds(500))
    }
    await cards.press(button)
    await cards.takeBack("push")
    #expect(cards.state.requests.isEmpty)
  }

  /// "Couldn't send the answer" with his words: they last until he has copied them.
  @Test func wordsThatDidntGetThroughAreThereToCopy() async {
    let id = NotchCardsFeature.Request.ID(feature: "claude", card: "lost")
    await bringOut(NotchCard(
      id: "lost", sender: "Claude", title: "Couldn't send the answer", buttons: [.init(id: "open", title: "Open chat", kind: .open)],
      draft: "так", app: "app"
    ))
    #expect(cards.inSight == "lost" && !cards.state.isOver)
    await cards.send(.frontAppChanged("app"))
    #expect(cards.inSight == nil && cards.state.mark?.count == 1 && draft("lost") == "так")
    await cards.send(.frontAppChanged("other"), .markPressed)
    await cards.pass(.seconds(1))
    await cards.send(.copyPressed(id))
    #expect(await cards.copies(1) == ["так"])
    await cards.press("open")
    #expect(await cards.answers(2) == ["claude": [.pressed(card: "lost", button: "open"), .ended(card: "lost")]])
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  @Test func aDraftKeepsWhatWasOnlyToBeSeen() async {
    await bringOut(.words("push", life: .untilSeen, app: "app"), .words("merge", life: .untilSeen, app: "app"))
    await write("так")
    await cards.send(.writingEnded, .frontAppChanged("app"))
    #expect(await cards.answers(1) == ["claude": [.ended(card: "merge")]])
    #expect(cards.inSight == nil && cards.state.mark?.count == 1 && draft() == "так")
    await cards.pass(.seconds(2 * 3600))
    #expect(cards.state.mark?.count == 1)
  }

  @Test func theWayToTheChatKeepsTheDraftToo() async {
    await bringOut(.words("push", life: .untilSeen))
    await write("так")
    await cards.send(.writingEnded)
    await cards.pass(.milliseconds(500))
    await cards.press("open")
    #expect(cards.inSight == nil && cards.state.mark?.count == 1 && draft() == "так")
  }

  @Test func hideThrowsNoWordsAway() async {
    await bringOut(.words("push"))
    await write("так")
    await cards.hide()
    #expect(cards.inSight == nil && cards.state.mark?.count == 1)
    await cards.send(.markPressed)
    await cards.pass(.seconds(1))
    await cards.hide()
    #expect(cards.state.mark?.count == 1 && draft() == "так")
    await cards.send(.markPressed)
    await cards.pass(.seconds(1))
    await write("")
    await cards.hide()
    #expect(await cards.answers(1) == ["claude": [.ended(card: "push")]])
  }

  @Test func anAnswerToChooseStillCounts() async {
    var card = NotchCard.words("push")
    card.rows = [.init(id: "0", title: "White"), .init(id: "1", title: "Black")]
    await bringOut(card)
    await write("так")
    await cards.press("1")
    #expect(await cards.answers(1) == ["claude": [.pressed(card: "push", button: "1")]])
  }
}

extension NotchCard {
  /// A question that takes own words too.
  static func words(_ id: String, life: Life = .untilAnswered, app: String? = nil) -> NotchCard {
    var card = question(id, life: life, app: app)
    card.buttons.append(Button(id: "write", title: "Other…", kind: .write))
    return card
  }
}
