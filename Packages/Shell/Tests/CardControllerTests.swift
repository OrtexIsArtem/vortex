import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// The panel of a card, off the displays, while the state of the cards changes under it. The pointer is the test's own.
@MainActor
@Suite(.timeLimit(.minutes(10)))
struct CardControllerTests {
  let cards = CardsHarness()
  let controller: CardController
  private let place = LockIsolated(Self.notch(x: -20_000))
  private let ears = Ears()
  private let pointer = LockIsolated(CGPoint.zero)
  /// The controller's; the rules have another.
  private let clock = ManualClock()

  init() {
    controller = CardController(
      place: { [place, ears] in (place.value, ears.window) },
      pointer: { [pointer] in pointer.value },
      clock: clock
    )
    controller.install(store: cards.store)
  }

  private final class Ears { var window: NSWindow? }

  private nonisolated static func notch(x: CGFloat, y: CGFloat = -20_000) -> CardPlace {
    .notch(CGRect(x: x, y: y, width: 185, height: 32), earWidth: 0)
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
    place.setValue(Self.notch(x: -25_000))
    controller.present(isCalled: false)
    #expect(controller.qaPanel !== panel)
  }

  /// What the person calls for comes out where he is. There it takes over the black of a card; a line's panel is never
  /// used again, as it has let clicks through.
  @Test
  func aCardCalledForTakesOverTheBlackOfACardAndNotOfALine() async throws {
    await cards.tell(.news("done"))
    await cards.pass(.seconds(1))
    controller.present(isCalled: false)
    defer { controller.qaPanel?.close() }
    let line = try #require(controller.qaPanel)
    await cards.ask(.chats())
    controller.present(isCalled: true)
    let chats = try #require(controller.qaPanel)
    #expect(chats !== line)
    await cards.takeBack("chats")
    await bringOut("push")
    controller.present(isCalled: false)
    let push = try #require(controller.qaPanel)
    await cards.ask(.chats("again"))
    controller.present(isCalled: true)
    #expect(cards.inSight == "again" && controller.qaPanel === push)
    place.setValue(Self.notch(x: -25_000))
    controller.present(isCalled: true)
    #expect(controller.qaPanel !== push)
  }

  private func bringOut(_ card: String) async {
    await cards.ask(.question(card))
    await cards.pass(.seconds(1.5))
  }

  /// Effects and animations take their own time; a test past its limit is cancelled.
  private func wait(until condition: () -> Bool) async {
    while !condition(), !Task.isCancelled { await Task.yield() }
    #expect(condition())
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

  /// A line has been out for a moment as a card takes its place: that lets clicks through for a half second of its own.
  @Test
  func aCardInALinesPlaceLetsClicksThroughAsLongAsAnyOther() async throws {
    await cards.tell(.news("done"))
    await cards.pass(.seconds(1))
    controller.present(isCalled: false)
    defer { controller.qaPanel?.close() }
    let panel = try #require(controller.qaPanel)
    await wait { clock.deadlines == [.milliseconds(500)] }
    clock.move(to: .milliseconds(300))
    await bringOut("push")
    controller.present(isCalled: false)
    #expect(controller.qaPanel === panel)
    await wait { clock.deadlines == [.milliseconds(800)] }
    #expect(panel.ignoresMouseEvents)
    clock.move(to: .milliseconds(800))
    await wait { !panel.ignoresMouseEvents }
  }

  /// The second of two quick clicks on the last answer is meant for that as well, not for what lies under the card: clicks
  /// go through it only as its black goes back, or once a line comes there.
  @Test(arguments: [false, true])
  func aSecondClickOnTheLastAnswerStaysOnTheCard(aLineFollows: Bool) async throws {
    await bringOut("push")
    controller.present(isCalled: true)
    let panel = try #require(controller.qaPanel)
    defer { panel.close() }
    if aLineFollows { await cards.tell(.news("done")) }
    await cards.pass(.seconds(1))
    controller.send(.buttonPressed(.init(feature: "claude", card: "push"), button: "yes"))
    await cards.pass(.zero)
    #expect(cards.inSight == nil && cards.line == (aLineFollows ? "done" : nil))
    if aLineFollows { controller.present(isCalled: false) } else { controller.dismiss() }
    let seen = Duration.seconds(aLineFollows ? CardMotion.hold : CardMotion.joy)
    await wait { clock.deadlines.first == seen }
    #expect(!panel.ignoresMouseEvents)
    clock.move(to: seen)
    await wait { panel.ignoresMouseEvents }
  }

  /// The one who waits goes to the card's edge and pulls. The panel has room for its paws below that until the pointer has
  /// stopped it, and it is back on its button.
  @Test
  func thePanelHasRoomForTheOneWhoClosesTheCard() async throws {
    await bringOut("push")
    controller.present(isCalled: true)
    let panel = try #require(controller.qaPanel)
    defer { panel.close() }
    let height = try #require(CardContent(cards.state)).size(at: place.value).height
    await wait { panel.frame.height == height }
    await cards.pass(.seconds(20))
    await wait { controller.qaClosing == .comes }
    #expect(panel.frame.height > height)
    await wait { clock.deadlines == [.seconds(CardMotion.arrival)] }
    clock.move(to: .seconds(1))
    await wait { controller.qaClosing == .pulls }
    await cards.pointer(isInside: true)
    await wait { controller.qaClosing == .caught && !clock.deadlines.isEmpty }
    clock.move(to: .seconds(2))
    await wait { controller.qaClosing == nil && panel.frame.height == height }
  }

  /// A line that has waited for the card to go takes its black over: the one who waits is done, not caught.
  @Test
  func theOneWhoClosesTheCardGoesWithItAsALineComes() async throws {
    await bringOut("push")
    controller.present(isCalled: true)
    let panel = try #require(controller.qaPanel)
    defer { panel.close() }
    await cards.tell(.news("done"))
    await cards.pass(.seconds(20))
    await wait { controller.qaClosing == .comes && !clock.deadlines.isEmpty }
    clock.move(to: .seconds(1))
    await wait { controller.qaClosing == .pulls }
    await cards.pass(.seconds(CardMotion.closing))
    #expect(cards.inSight == nil && cards.line == "done")
    controller.present(isCalled: false)
    #expect(controller.qaPanel === panel && controller.qaClosing == .folds)
  }

  /// The order to go may come late, as something else is out by then: that stays.
  @Test
  func whatHasComeOutSinceStays() async throws {
    await bringOut("push")
    controller.present(isCalled: false)
    let panel = try #require(controller.qaPanel)
    defer { panel.close() }
    controller.dismiss()
    #expect(controller.qaPanel === panel)
    await cards.takeBack("push")
    controller.dismiss()
    #expect(controller.qaPanel == nil && panel.ignoresMouseEvents)
  }

  /// It gives the keyboard back as soon as he has done, also when the keyboard went by itself.
  @Test(arguments: [false, true])
  func aCardMayTakeTheKeyboardOnlyWhileHeWrites(itGoesByItself: Bool) async throws {
    await cards.ask(.words("push"))
    await cards.pass(.seconds(1.5))
    controller.present(isCalled: false)
    defer { controller.qaPanel?.close() }
    let panel = try #require(controller.qaPanel as? VortexPanel)
    #expect(!panel.canBecomeKey)
    cards.store.send(.buttonPressed(.init(feature: "claude", card: "push"), button: "write"))
    await wait { panel.canBecomeKey && panel.firstResponder is CardTextView.Line }
    if itGoesByItself { panel.onKeyboardLost?() } else { panel.cancelOperation(nil) }
    await wait { !panel.canBecomeKey }
    #expect(!cards.state.isWriting && !panel.canBecomeKey && panel.isVisible)
  }

  /// As he ends his words the pointer may be on a display without a notch: the card stays below the ears it came out of.
  @Test
  func theCardStaysBelowItsEars() async throws {
    let ears = VortexPanel(acceptsKey: false, root: NSView(), content: Color.clear)
    ears.setFrame(CGRect(x: -20_000, y: -20_000, width: 185, height: 32), display: true)
    ears.orderFrontRegardless()
    self.ears.window = ears
    await cards.ask(.words("push"))
    await cards.pass(.seconds(1.5))
    controller.present(isCalled: false)
    let panel = try #require(controller.qaPanel as? VortexPanel)
    defer { [ears, panel].forEach { $0.close() } }
    cards.store.send(.buttonPressed(.init(feature: "claude", card: "push"), button: "write"))
    await wait { panel.canBecomeKey }
    self.ears.window = nil
    panel.cancelOperation(nil)
    await wait { !panel.canBecomeKey }
    let order = NSWindow.windowNumbers()?.map(\.intValue).filter { [ears.windowNumber, panel.windowNumber].contains($0) }
    #expect(order == [ears.windowNumber, panel.windowNumber])
  }

  /// Under the menu bar icon a card has a shadow. That goes only as the card gets lower, or it would stand around the last
  /// one; at every other turn it stays.
  @Test
  func theShadowGoesOnlyForALowerCard() async throws {
    let icon = CGRect(x: -19_000, y: -20_000, width: 24, height: 24)
    place.setValue(.menuBar(icon: icon, visibleFrame: CGRect(x: -20_000, y: -20_900, width: 1_512, height: 900)))
    let text = String(repeating: "Independent tests take longer. ", count: 4)
    await cards.ask(.question("push"), .question("merge", title: text, text: text), .question("tests"))
    await cards.pass(.seconds(1.5))
    controller.present(isCalled: false)
    let panel = try #require(controller.qaPanel)
    defer { panel.close() }
    // It is soon back, once the card is still.
    let hasLostIt = LockIsolated(false)
    let shadow = panel.observe(\.hasShadow, options: .new) { if $1.newValue == false { hasLostIt.setValue(true) } }
    defer { shadow.invalidate() }
    let height = panel.frame.height
    await cards.send(.nextPressed)
    await wait { panel.frame.height > height }
    #expect(cards.inSight == "merge" && !hasLostIt.value)
    await cards.pass(.seconds(1))
    await cards.send(.nextPressed)
    await wait { hasLostIt.value }
  }

  /// He turns to a permission: its answer wakes once all of the box was in sight. A short one the view reads itself; the
  /// end of a long one shows here in the midst of a redraw, as the panel gets its new size.
  @Test(arguments: [3, 60])
  func theAnswerWakesAsTheBoxWasRead(lines: Int) async throws {
    let box = NotchCard.Box(lines: (1...lines).map { .init(text: "line \($0)") })
    var push = NotchCard.permission("push")
    push.box = box
    await cards.ask(.question("merge"), push)
    await cards.pass(.seconds(1.5))
    controller.present(isCalled: false)
    let panel = try #require(controller.qaPanel)
    defer { panel.close() }
    let resized = NotificationCenter.default.publisher(for: NSWindow.didResizeNotification, object: panel).first().sink { _ in
      if lines == 60 { controller.send(.boxRead(.init(feature: "claude", card: "push"), box)) }
    }
    defer { resized.cancel() }
    await cards.send(.nextPressed)
    let view = panel.contentView?.subviews.first as? NSHostingView<CardPanelView>
    let model = try #require(view?.rootView.model)
    await wait { cards.state.pressable.contains("allow") && model.content == CardContent(cards.state) }
  }

  /// The card that waits is measured once, and again as it says something else or the notch is elsewhere.
  @Test
  func thePlaceOfTheNextFollowsItsWords() async {
    let text = String(repeating: "Independent tests take longer. ", count: 4)
    cards.startTyping()
    await cards.ask(.question("push", title: text, text: text))
    await cards.pass(.seconds(1.5))
    pointer.setValue(CGPoint(x: -19_900, y: -20_190))
    #expect(controller.isPlaceTaken() && controller.isPlaceTaken())
    await cards.ask(.question("push"))
    #expect(!controller.isPlaceTaken())
    place.setValue(Self.notch(x: -20_000, y: -20_100))
    #expect(controller.isPlaceTaken())
  }
}
