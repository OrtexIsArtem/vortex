import AppKit
import ComposableArchitecture
import Testing
import VortexCore

@testable import VortexShell

/// The panel of a card, off the displays, while the state of the cards changes under it. The pointer is the test's own.
@MainActor
@Suite(.timeLimit(.minutes(ProcessInfo.processInfo.environment["CI"] == nil ? 1 : 10)))
struct CardControllerTests {
  let cards = CardsHarness()
  let controller: CardController
  private let notch = LockIsolated(CGRect(x: -20_000, y: -20_000, width: 185, height: 32))
  private let pointer = LockIsolated(CGPoint.zero)

  init() {
    controller = CardController(
      place: { [notch] in (.notch(notch.value, earWidth: 0), nil) },
      pointer: { [pointer] in pointer.value }
    )
    controller.install(store: cards.store)
  }

  /// He answers the taller of two requests and leaves the pointer where the button was: the shorter one's panel goes from
  /// under it, which AppKit doesn't say.
  @Test
  func aPanelThatShrinksFromUnderThePointerSaysThatItHasLeft() async throws {
    let text = String(repeating: "Independent tests take longer. ", count: 4)
    await cards.ask(.question("push", title: text, text: text), .question("merge"))
    await cards.pass(.seconds(1.5))
    var events = controller.events().makeAsyncIterator()
    controller.present(isCalled: false)
    defer { controller.qaPanel?.close() }
    #expect(await events.next() == .pointerChanged(isInside: false))
    let frame = try #require(controller.qaPanel?.frame)
    pointer.setValue(CGPoint(x: frame.midX, y: frame.minY + 10))
    controller.pointerMoved()
    #expect(await events.next() == .pointerChanged(isInside: true))
    await cards.press("yes")
    #expect(await events.next() == .pointerChanged(isInside: false))
  }

  /// The black of a line that is out becomes the card's, in one panel; at another notch it is a new one.
  @Test
  func aCardTakesOverTheBlackOfTheLineBeforeIt() async throws {
    await cards.tell(.news("done"))
    await cards.pass(.seconds(1))
    controller.present(isCalled: false)
    let panel = try #require(controller.qaPanel)
    defer { controller.qaPanel?.close() }
    #expect(cards.line == "done")
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1.5))
    controller.present(isCalled: false)
    #expect(cards.inSight == "push" && controller.qaPanel === panel)
    notch.withValue { $0.origin.x -= 5_000 }
    controller.present(isCalled: false)
    #expect(controller.qaPanel !== panel)
  }

  /// A panel that has ever let clicks through takes those beside its outline from then on, so a called one never does.
  @Test
  func onlyACardThatComesByItselfLetsClicksThroughAtFirst() async {
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1.5))
    defer { controller.qaPanel?.close() }
    controller.present(isCalled: true)
    #expect(controller.qaPanel?.ignoresMouseEvents == false)
    controller.present(isCalled: false)
    #expect(controller.qaPanel?.ignoresMouseEvents == true)
  }
}
