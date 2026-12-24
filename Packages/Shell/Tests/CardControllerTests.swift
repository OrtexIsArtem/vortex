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
    let panel = try await out(), height = try #require(height)
    defer { controller.qaPanel?.close() }
    await wait { panel.frame.height == height }
    pointer.setValue(CGPoint(x: panel.frame.midX, y: panel.frame.minY + 10))
    controller.pointerMoved()
    #expect(cards.state.isPointerInside)
    await cards.send()
    await cards.pass(.seconds(1))
    await cards.press("yes")
    await wait { cards.inSight == "merge" && !cards.state.isPointerInside }
  }

  /// His hand rests where a line, and then a card, comes out by itself: under a pointer that only lies there both go as
  /// they do anywhere. Once it has moved it is on the card.
  @Test
  func aPointerThatWasThereFirstIsOnItOnlyOnceItHasMoved() async throws {
    pointer.setValue(CGPoint(x: -19_900, y: -20_010))
    await cards.tell(.news("done"))
    let line = try await out(after: .seconds(1))
    defer { controller.qaPanel?.close() }
    // Two fingers there are meant for what is under the line.
    try scroll(on: line)
    #expect(cards.line == "done" && !cards.state.isPointerInside)
    await cards.pass(.seconds(2))
    #expect(cards.line == nil)
    await wait { controller.qaPanel == nil }
    await cards.ask(.question("push"))
    _ = try await out()
    #expect(cards.inSight == "push" && !cards.state.isPointerInside)
    pointer.setValue(CGPoint(x: -19_899, y: -20_010))
    controller.pointerMoved()
    #expect(cards.state.isPointerInside)
    // Back to the very same point it still is.
    pointer.setValue(CGPoint(x: -19_900, y: -20_010))
    controller.pointerMoved()
    #expect(cards.state.isPointerInside)
  }

  /// He reads a long command with two fingers, or answers the first of two questions, and the pointer stays where it was:
  /// he is at it all the same. That a box was read the view says by itself, and a click that comes too soon was meant for
  /// what is under the card, as its other half may be.
  @Test(arguments: ["scrolls", "answers", "clicks too soon", "reads"])
  func whoeverScrollsOrClicksWithoutAMoveIsAtIt(how: String) async throws {
    pointer.setValue(CGPoint(x: -19_900, y: -20_010))
    cards.isPlaceTaken = true
    cards.restPointer()
    let push = NotchCard.permission("push", "a")
    await cards.ask(push, .question("merge"))
    let panel = try await out(after: .seconds(how == "clicks too soon" ? 1.6 : 2))
    defer { panel.close() }
    #expect(cards.inSight == "push" && !cards.state.isPointerInside)
    switch how {
    case "scrolls": try scroll(on: panel)
    case "reads": controller.send(.boxRead(.init(feature: "claude", card: "push"), try #require(push.box)))
    default: controller.send(.buttonPressed(.init(feature: "claude", card: "push"), button: "deny"))
    }
    #expect(cards.inSight == (how == "answers" ? "merge" : "push"))
    #expect(cards.state.isPointerInside == ["scrolls", "answers"].contains(how))
  }

  private func scroll(on panel: NSWindow) throws {
    let scroll = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -5, wheel2: 0, wheel3: 0)
    panel.sendEvent(try #require(scroll.flatMap(NSEvent.init(cgEvent:))))
  }

  /// He calls the card with the pointer: it is on it from the first moment on.
  @Test
  func aPointerThatCalledTheCardIsOnIt() async throws {
    pointer.setValue(CGPoint(x: -19_900, y: -20_010))
    await cards.ask(.chats())
    _ = try await out(after: .zero)
    defer { controller.qaPanel?.close() }
    await wait { cards.state.isPointerInside }
  }

  /// The black of a line that is out becomes the card's, in one panel; at another notch it is a new one.
  @Test
  func aCardTakesOverTheBlackOfTheLineBeforeIt() async throws {
    await cards.tell(.news("done"))
    let panel = try await out()
    defer { controller.qaPanel?.close() }
    #expect(cards.line == "done")
    await cards.ask(.question("push"))
    #expect(try await out() === panel && cards.inSight == "push")
    place.setValue(Self.notch(x: -25_000))
    controller.present()
    #expect(controller.qaPanel != nil && controller.qaPanel !== panel)
  }

  /// What the person calls for comes out where he is. There it takes over the black of a card; a line's panel is never
  /// used again, as it has let clicks through.
  @Test
  func aCardCalledForTakesOverTheBlackOfACardAndNotOfALine() async throws {
    await cards.tell(.news("done"))
    defer { controller.qaPanel?.close() }
    let line = try await out()
    await cards.ask(.chats())
    #expect(try await out(after: .zero) !== line)
    await cards.takeBack("chats")
    await cards.ask(.question("push"))
    let push = try await out()
    await cards.ask(.chats("again"))
    #expect(try await out(after: .zero) === push && cards.inSight == "again")
    place.setValue(Self.notch(x: -25_000))
    controller.present()
    #expect(controller.qaPanel !== push)
  }

  /// No display for a moment, as with the lid closed: what has come meanwhile is out once one is back.
  @Test
  func whatCameWithoutADisplayComesOutOnTheNextOne() async {
    let display = LockIsolated<CardPlace?>(nil)
    let controller = CardController(place: { display.value.map { ($0, nil) } }, pointer: { .zero }, clock: clock)
    controller.install(store: cards.store)
    await cards.ask(.question("push"))
    await cards.pass(.seconds(1.5))
    for _ in 0..<500 { await Task.yield() }
    #expect(cards.inSight == "push" && controller.qaPanel == nil)
    display.setValue(place.value)
    controller.present()
    #expect(controller.qaPanel != nil)
    controller.qaPanel?.close()
  }

  /// It rests right below the card, where the panel has room for what moves: that isn't on the card, neither as a request
  /// joins nor as the one who waits comes to close it, whom that would stop.
  @Test(arguments: [false, true])
  func aPointerRightBelowTheCardIsNotOnIt(aRequestJoins: Bool) async throws {
    await cards.ask(.question("push"))
    let panel = try await out()
    defer { panel.close() }
    let height = try #require(height)
    await wait { panel.frame.height == height }
    pointer.setValue(CGPoint(x: panel.frame.midX, y: panel.frame.minY - 8))
    controller.pointerMoved()
    if aRequestJoins {
      await cards.ask(.question("merge"))
      _ = try await out(after: .seconds(1))
      #expect(cards.position == "1 of 2")
    } else {
      await cards.pass(.seconds(20))
    }
    for _ in 0..<2_000 { await Task.yield() }
    #expect(cards.state.open?.isTouched == false && cards.state.isClosing == !aRequestJoins)
    #expect((controller.qaClosing == .comes) == !aRequestJoins)
  }

  /// The panel once it shows what the state says, so much later.
  private func out(after time: Duration = .seconds(1.5)) async throws -> NSWindow {
    await cards.pass(time)
    await wait { CardContent(cards.state).map { $0 == model?.content } ?? false }
    return try #require(controller.qaPanel)
  }

  private var model: CardPanelModel? {
    (controller.qaPanel?.contentView?.subviews.first as? NSHostingView<CardPanelView>)?.rootView.model
  }

  /// Of what is out, once it is still.
  private var height: CGFloat? { CardContent(cards.state)?.size(at: place.value).height }

  /// Effects and animations take their own time; a test past its limit is cancelled.
  private func wait(until condition: () -> Bool) async {
    while !condition(), !Task.isCancelled { await Task.yield() }
    #expect(condition())
  }

  /// Hidden and called back from the mark.
  private func callBack(_ card: NotchCard) async throws -> NSWindow {
    await cards.ask(card)
    await cards.pass(.seconds(1.5))
    await cards.hide()
    await wait { controller.qaPanel == nil }
    await cards.send(.markPressed)
    return try await out(after: .zero)
  }

  /// A panel that has ever let clicks through takes those beside its outline from then on, so a called one never does.
  @Test
  func onlyACardThatComesByItselfLetsClicksThroughAtFirst() async throws {
    defer { controller.qaPanel?.close() }
    await cards.ask(.question("push"))
    #expect(try await out().ignoresMouseEvents)
    await cards.takeBack("push")
    #expect(try await !callBack(.question("merge")).ignoresMouseEvents)
  }

  /// A line has been out for a moment as a card takes its place: that lets clicks through for a half second of its own.
  @Test
  func aCardInALinesPlaceLetsClicksThroughAsLongAsAnyOther() async throws {
    await cards.tell(.news("done"))
    let panel = try await out(after: .zero)
    defer { controller.qaPanel?.close() }
    await wait { clock.deadlines == [.milliseconds(500)] }
    clock.move(to: .milliseconds(300))
    await cards.ask(.question("push"))
    #expect(try await out() === panel)
    await wait { clock.deadlines == [.milliseconds(800)] }
    #expect(panel.ignoresMouseEvents)
    clock.move(to: .milliseconds(800))
    await wait { !panel.ignoresMouseEvents }
  }

  /// The second of two quick clicks on the last answer is meant for that as well, not for what lies under the card: clicks
  /// go through it only as its black goes back, or once a line comes there.
  @Test(arguments: [false, true])
  func aSecondClickOnTheLastAnswerStaysOnTheCard(aLineFollows: Bool) async throws {
    let panel = try await callBack(.question("push"))
    defer { panel.close() }
    if aLineFollows { await cards.tell(.news("done")) }
    await cards.pass(.seconds(1))
    controller.send(.buttonPressed(.init(feature: "claude", card: "push"), button: "yes"))
    await cards.pass(.zero)
    #expect(cards.inSight == nil && cards.line == (aLineFollows ? "done" : nil))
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
    await cards.ask(.question("push"))
    let panel = try await out()
    defer { panel.close() }
    let height = try #require(height)
    await wait { panel.frame.height == height && clock.deadlines == [.milliseconds(500)] }
    clock.move(to: .milliseconds(500))
    await cards.pass(.seconds(20))
    await wait { controller.qaClosing == .comes }
    #expect(panel.frame.height > height)
    await wait { clock.deadlines == [.milliseconds(500) + .seconds(CardMotion.arrival)] }
    clock.move(to: .seconds(2))
    await wait { controller.qaClosing == .pulls }
    pointer.setValue(CGPoint(x: panel.frame.midX, y: panel.frame.midY))
    controller.pointerMoved()
    await wait { controller.qaClosing == .caught && !clock.deadlines.isEmpty }
    clock.move(to: .seconds(3))
    await wait { controller.qaClosing == nil && panel.frame.height == height }
  }

  /// A line that has waited for the card to go takes its black over: the one who waits is done, not caught.
  @Test
  func theOneWhoClosesTheCardGoesWithItAsALineComes() async throws {
    await cards.ask(.question("push"))
    let panel = try await out()
    defer { panel.close() }
    await wait { clock.deadlines == [.milliseconds(500)] }
    clock.move(to: .milliseconds(500))
    await cards.tell(.news("done"))
    await cards.pass(.seconds(20))
    await wait { controller.qaClosing == .comes && !clock.deadlines.isEmpty }
    clock.move(to: .seconds(2))
    await wait { controller.qaClosing == .pulls }
    #expect(try await out(after: .seconds(CardMotion.closing)) === panel)
    #expect(cards.inSight == nil && cards.line == "done" && controller.qaClosing == .folds)
  }

  /// It goes, and what comes next has a panel of its own.
  @Test
  func whatIsOverGoes() async throws {
    await cards.ask(.question("push"))
    let panel = try await out()
    defer { panel.close() }
    await cards.takeBack("push")
    await wait { controller.qaPanel == nil && panel.ignoresMouseEvents }
  }

  /// It gives the keyboard back as soon as he has done, also when the keyboard went by itself.
  @Test(arguments: [false, true])
  func aCardMayTakeTheKeyboardOnlyWhileHeWrites(itGoesByItself: Bool) async throws {
    await cards.ask(.words("push"))
    let panel = try #require(try await out() as? VortexPanel)
    defer { controller.qaPanel?.close() }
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
    let panel = try #require(try await out() as? VortexPanel)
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
    let panel = try await out()
    defer { panel.close() }
    // It is soon back, once the card is still.
    await wait { panel.hasShadow }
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
    let panel = try await out()
    defer { panel.close() }
    let resized = NotificationCenter.default.publisher(for: NSWindow.didResizeNotification, object: panel).first().sink { _ in
      if lines == 60 { controller.send(.boxRead(.init(feature: "claude", card: "push"), box)) }
    }
    defer { resized.cancel() }
    await cards.send(.nextPressed)
    let model = try #require(model)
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
