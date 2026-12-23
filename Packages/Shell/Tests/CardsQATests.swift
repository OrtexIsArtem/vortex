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
  }
}
