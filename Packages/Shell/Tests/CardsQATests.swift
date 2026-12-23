import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// `card press=…` in a QA run stands for the person's click, so it can only do what a click could.
@MainActor
struct CardsQATests {
  @Test
  func onlyWhatShowsCanBePressed() throws {
    func isRefused(_ control: String, in state: NotchCardsFeature.State) -> Bool {
      (try? CardsQA.press(control, in: state)) == nil
    }
    var state = NotchCardsFeature.State()
    #expect(["yes", "hide", "next", "line"].allSatisfy { isRefused($0, in: state) })

    let ids = ["push", "merge"].map { NotchCardsFeature.Request.ID(feature: "claude", card: $0) }
    for id in ids {
      state.requests.append(.init(id: id, card: .question(id.card), cameAt: .zero, cameAtTheMac: .zero, phase: .out))
    }
    state.open = .init(on: ids[0], isCalled: false, at: .zero)
    #expect(try CardsQA.press("yes", in: state) == .buttonPressed(ids[0], button: "yes"))
    #expect(try CardsQA.press("hide", in: state) == .hidePressed(ids[0]))
    #expect(try CardsQA.press("next", in: state) == .nextPressed)
    #expect(["previous", "later", "line"].allSatisfy { isRefused($0, in: state) })

    state.requests[0].isTakenBack = true
    #expect(isRefused("yes", in: state))
    #expect(try CardsQA.press("hide", in: state) == .hidePressed(ids[0]))

    // A row is a button too, unless it leads nowhere.
    let chats = NotchCardsFeature.Request.ID(feature: "claude", card: "chats")
    state.requests = [.init(id: chats, card: .chats(), cameAt: .zero, cameAtTheMac: .zero, phase: .out)]
    state.open = .init(on: chats, isCalled: true, at: .zero)
    #expect(try CardsQA.press("a", in: state) == .buttonPressed(chats, button: "a"))
    #expect(isRefused("c", in: state) && isRefused("read", in: state))

    // Allow shows once the box was read.
    let push = NotchCard.permission("push", "git push")
    state.requests = [.init(id: ids[0], card: push, cameAt: .zero, cameAtTheMac: .zero, phase: .out)]
    state.open = .init(on: ids[0], isCalled: false, at: .zero)
    #expect(isRefused("allow", in: state))
    state.take(try CardsQA.press("read", in: state), at: .zero)
    #expect(try CardsQA.press("allow", in: state) == .buttonPressed(ids[0], button: "allow"))

    // Where he may choose several, the main button does once a row is ticked.
    let sounds = NotchCardsFeature.Request.ID(feature: "claude", card: "sounds")
    state.requests = [.init(id: sounds, card: .several("sounds"), cameAt: .zero, cameAtTheMac: .zero, phase: .out)]
    state.open = .init(on: sounds, isCalled: false, at: .zero)
    #expect(isRefused("answer", in: state))
    state.take(try CardsQA.press("2", in: state), at: .zero)
    #expect(try CardsQA.press("answer", in: state) == .buttonPressed(sounds, button: "answer"))
    #expect(CardsQA.State(state).card == "sounds 1 of 1 chosen=2")
  }

  /// The dump tells how long the person's own words are, never the words.
  @Test
  func hisWordsStayOutOfTheDump() throws {
    let id = NotchCardsFeature.Request.ID(feature: "claude", card: "push")
    var state = NotchCardsFeature.State()
    state.requests = [.init(id: id, card: .words("push"), cameAt: .zero, cameAtTheMac: .zero, phase: .out)]
    state.open = .init(on: id, isCalled: false, at: .zero)
    #expect(["back", "copy"].allSatisfy { (try? CardsQA.press($0, in: state)) == nil })
    state.open?.write(true, at: .zero)
    state.requests[0].draft = "Так"
    #expect(try CardsQA.press("back", in: state) == .writingEnded && (try? CardsQA.press("copy", in: state)) == nil)
    state.requests[0].isTakenBack = true
    #expect(try CardsQA.press("copy", in: state) == .copyPressed(id))
    #expect(CardsQA.State(state).card == "push 1 of 1 over writing draft=3")
  }
}
