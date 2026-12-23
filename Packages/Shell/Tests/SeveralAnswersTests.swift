import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// A card that takes several answers: ticks, and one button that sends them.
@MainActor
@Suite(.timeLimit(.minutes(10)))
struct SeveralAnswersTests {
  let cards = CardsHarness()

  private func bringOut(_ requests: NotchCard...) async {
    for request in requests { await cards.ask(request) }
    await cards.pass(.seconds(1.5))
  }
  private var chosen: [String]? { cards.state.open.flatMap { cards.state.requests[id: $0.inSight]?.chosen } }

  /// A click sets a tick or takes it away, and the card stays. The white button does nothing without one, and sends them in
  /// the card's order.
  @Test func theTicksGoTogether() async {
    await bringOut(.several("sounds"))
    await cards.press("answer")
    for row in ["2", "1", "0", "1"] { await cards.press(row) }
    #expect(cards.inSight == "sounds" && chosen == ["0", "2"])
    #expect(await cards.answers(0).isEmpty)
    await cards.press("0")
    await cards.press("2")
    #expect(chosen == [] && !cards.state.pressable.contains("answer"))
    await cards.press("answer")
    #expect(cards.inSight == "sounds")
    await cards.press("2")
    await cards.press("0")
    await cards.press("answer")
    #expect(await cards.answers(1) == ["claude": [.chose(card: "sounds", rows: ["0", "2"], text: nil)]])
    #expect(cards.inSight == nil && cards.state.mark == nil)
  }

  /// Whichever of the two he presses, what he has written goes with what he has ticked; and his words alone are an answer too.
  @Test(arguments: ["write", "answer"], [["1"], []]) func hisWordsGoWithTheTicks(button: String, rows: [String]) async {
    await bringOut(.several("sounds"))
    await cards.press("write")
    await cards.pass(.milliseconds(500))
    for row in rows { await cards.press(row) }
    #expect(cards.state.isWriting && chosen == rows)
    await cards.send(.typed(.init(feature: "claude", card: "sounds"), " тихіше "))
    if button == "answer" {
      await cards.send(.writingEnded)
      await cards.pass(.milliseconds(500))
    }
    await cards.press(button)
    let isSent = button == "write" || !rows.isEmpty
    #expect(await cards.answers(isSent ? 1 : 0) == (isSent ? ["claude": [.chose(card: "sounds", rows: rows, text: "тихіше")]] : [:]))
    #expect(cards.inSight == (isSent ? nil : "sounds"))
  }

  /// They are there again after a turn, after Hide and after the card has folded.
  @Test func theTicksLiveAsLongAsTheRequest() async {
    await bringOut(.several("sounds"), .question("push"))
    await cards.press("1")
    await cards.send(.nextPressed)
    await cards.pass(.seconds(1))
    await cards.send(.previousPressed)
    #expect(chosen == ["1"])
    await cards.pass(.milliseconds(500))
    await cards.hide()
    for _ in 1...2 {
      // First with the other one, then by itself.
      await cards.pass(.untilItFolds)
      await cards.send(.markPressed)
      #expect(cards.inSight == "sounds" && chosen == ["1"])
    }
    await cards.pass(.seconds(1))
    var card = NotchCard.several("sounds")
    card.text = "Later you can change it"
    await cards.ask(card)
    #expect(chosen == ["1"])
    // Another answer under the same tick isn't what he chose.
    card.rows[1].title = "Everything"
    await cards.ask(card)
    #expect(chosen == [])
  }

  @Test func aTickIsDeafAtFirstToo() async {
    await cards.ask(.several("sounds"))
    await cards.pass(.milliseconds(1_499))
    await cards.press("0")
    #expect(cards.inSight == "sounds" && chosen == [])
    await cards.pass(.milliseconds(1))
    await cards.press("0")
    #expect(chosen == ["0"])
  }
}

extension NotchCard {
  /// Claude's question that takes several answers.
  static func several(_ id: String) -> NotchCard {
    NotchCard(
      id: id, sender: "Claude", title: "Which notifications?",
      rows: ["A sound", "A banner", "A badge"].enumerated().map { .init(id: "\($0)", title: $1, detail: "As it comes") },
      takesSeveral: true,
      buttons: [
        Button(id: "open", title: "Open chat", kind: .open), Button(id: "write", title: "Other…", kind: .write),
        Button(id: "answer", title: "Answer", kind: .main),
      ],
      life: .untilAnswered
    )
  }
}
