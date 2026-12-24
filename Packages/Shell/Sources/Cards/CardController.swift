import AppKit
import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Draws what is out at the closed notch (NotchCardsFeature): a card, or a line of news, in a panel that grows out of the
/// notch right below its ears, or drops under the menu bar icon on a display without one. What takes the place of
/// something that is out keeps its panel, so there is one black; otherwise the panel is new, as that can't be stuck on
/// another Space (`VortexPanel.replacement`).
///
/// It only draws the feature's state and reports the pointer; the views send what the person presses.
@MainActor
final class CardController {
  static let shared = CardController()

  /// A panel that is out, and what it was brought out for.
  private struct Out {
    let shown: NotchCardsFeature.Shown
    let panel: VortexPanel
    let model: CardPanelModel
    /// Those of its notch, which it stays below.
    let ears: NSWindow?

    var isCard: Bool { if case .card = shown { true } else { false } }
  }

  private var store: StoreOf<NotchCardsFeature>?
  private var changes: ObserveToken?
  private var out: Out?
  /// Ends the time in which clicks go through what is out.
  private var untilClicks: Task<Void, Never>?
  /// The one who waits closes the card, or is on its way back.
  private var closing: Task<Void, Never>?
  /// The last size of what waits to come out: it stands as long as that says the same at the same place.
  private var nextSize: (content: CardContent, place: CardPlace, size: CGSize)?
  /// Where the pointer lay as something came out by itself: it isn't on that until it moves, clicks or scrolls. Nil: it has.
  private var restingPointer: CGPoint?
  #if DEBUG
    private var qaIsPointerInPlace = false
    /// Another one each time the pretended pointer moves.
    private var qaPointer = CGPoint.zero
  #endif
  private let findPlace: @MainActor () -> (place: CardPlace, ears: NSWindow?)?
  private let pointer: @MainActor () -> CGPoint
  private let clock: any Clock<Duration>

  /// Where a card stands and where the pointer is; a test has its own, and its own time.
  init(
    place: @escaping @MainActor () -> (place: CardPlace, ears: NSWindow?)? = { WindowController.shared.cardPlace() },
    pointer: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
    clock: any Clock<Duration> = ContinuousClock()
  ) {
    findPlace = place
    self.pointer = pointer
    self.clock = clock
  }

  /// Call once at launch.
  func install(store: StoreOf<NotchCardsFeature>) {
    self.store = store
    changes = observe { [weak self] in
      _ = (store.shown, CardContent(store.state), store.isClosing)
      // Not in here, where no change is heard: a view that is laid out by it may say that its box was read.
      Task { self?.follow() }
    }
  }

  /// Brings the panel in line with the state, whatever has changed since the last time.
  private func follow() {
    if store?.shown == nil { dismiss() } else if store?.shown == out?.shown { redraw() } else { present() }
  }

  // MARK: - Coming and going

  /// Brings out what the state shows, on the display with the pointer; as displays come and go it is placed anew, also what
  /// came while there was none. One that the person called takes a click at once.
  func present() {
    guard let store, let shown = store.shown, let content = CardContent(store.state), let (place, ears) = findPlace()
    else { return }
    let isCalled = store.open?.isCalled ?? false
    if isCalled { restingPointer = nil } else if out == nil { restingPointer = pointerNow }
    if let out, !isCalled || out.isCard, hangs(content, at: place, where: out.panel) {
      self.out = Out(shown: shown, panel: out.panel, model: out.model, ears: ears)
      redraw()
    } else {
      bringOut(content, as: shown, at: place, below: ears)
    }
    // Once a panel has let clicks through, macOS gives it also those beside its outline: one that was called never does.
    if !isCalled || WindowController.shared.isQAVisible { takeClicks(after: CardRules.deafTime) }
    // What has just come out doesn't know of the pointer that rests there. As it changes later the panel is taller than the
    // card for a moment, and a pointer right below isn't on it: `fit` asks again once it is still.
    pointerMoved()
  }

  /// Whether it would hang from the same point as `panel`: then its black goes on.
  private func hangs(_ content: CardContent, at place: CardPlace, where panel: VortexPanel) -> Bool {
    let last = panel.frame, next = frame(for: content.size(at: place), at: place)
    return panel.isOnActiveSpace && last.maxY == next.maxY && abs(last.midX - next.midX) < 1
  }

  private func bringOut(_ content: CardContent, as shown: NotchCardsFeature.Shown, at place: CardPlace, below ears: NSWindow?) {
    let last = out
    let model = CardPanelModel(content: content, place: place)
    let panel = Self.makePanel(
      model: model, send: { [weak self] in self?.send($0) }, onSwipe: { [weak self] in self?.send($0, isSwipe: true) },
      onPointer: { [weak self] in self?.pointerMoved(isUsed: $0) }
    )
    let out = Out(shown: shown, panel: panel, model: model, ears: ears)
    self.out = out
    panel.setFrame(frame(for: model.stage.size, at: place, isMoving: true), display: true)
    orderIn(panel, below: ears)
    last.map(close)
    if content.id != last?.model.content.id { announce(content) }

    // Grows on the next run loop turn, after the notch's outline has been drawn once.
    Task {
      guard self.out?.panel === panel else { return }
      animate(.spring(CardMotion.drop)) {
        model.comeOut()
      } completion: {
        self.fit(out)
      }
    }
  }

  private func orderIn(_ panel: VortexPanel, below ears: NSWindow?) {
    if let ears {
      panel.order(.below, relativeTo: ears.windowNumber)
    } else {
      panel.orderFrontRegardless()
    }
  }

  /// The keyboard goes to the card as the person begins to write there, and back to the app in front once he doesn't.
  private func turnKeyboard(to out: Out, _ isWriting: Bool) {
    if isWriting {
      if !out.panel.acceptsKey { out.panel.takeKeyboard() }
    } else {
      out.panel.giveKeyboardBack { orderIn($0, below: out.ears) }
    }
  }

  /// The outline is still: the panel is as large as the card again. Out of the notch it has no shadow, as the window has
  /// none; under the menu bar icon the shadow lifts it.
  private func fit(_ out: Out) {
    guard self.out?.panel === out.panel else { return }
    out.panel.setFrame(frame(for: out.model.stage.size, at: out.model.place), display: true)
    if out.model.place.notch == nil {
      out.panel.hasShadow = true
      out.panel.invalidateShadow()
    }
    // AppKit doesn't say so when a panel goes from under a still pointer.
    pointerMoved()
  }

  private func dismiss() {
    guard let out else { return }
    self.out = nil
    // The pointer may rest on the notch: that opens nothing by itself. The ears are those the card goes back into by then.
    WindowController.shared.resetNotchHover()
    close(out)
  }

  /// The outline goes back into the notch, then its panel goes. On its way it takes no clicks.
  private func close(_ out: Out) {
    turnKeyboard(to: out, false)
    out.panel.hasShadow = false
    animate(CardMotion.back(isAnswered: out.model.isAnswered)) {
      out.model.goBack(earWidth: WindowController.shared.earWidth)
    } completion: {
      out.panel.close()
    }
    letClicksThrough(out)
  }

  /// What is out changed: the next request slides in, or a card comes in a line's place, and the outline follows, its top
  /// edge in place. The panel has room for both while they move, and no shadow around one that gets lower.
  private func redraw() {
    guard let store, let content = CardContent(store.state), let out else { return }
    let (panel, model) = (out.panel, out.model)
    letBeClosed(out, store.isClosing, by: content)
    guard content != model.content else { return }
    if content == model.content.read { return model.read() }
    turnKeyboard(to: out, store.isWriting)
    if content.id != model.content.id { announce(content) }
    let last = model.stage.size
    let size = content.size(at: model.place)
    if size.height < last.height { panel.hasShadow = false }
    panel.setFrame(panel.frame.union(frame(for: size, at: model.place, isMoving: true)), display: true)
    animate(CardMotion.turn(isLower: size.height < last.height, isAnswered: model.isAnswered)) {
      model.show(content, size: size)
    } completion: {
      if model.stage.size == size { self.fit(out) }
    }
  }

  /// The one who waits closes the card, or is stopped; or a line that has waited takes the black over as the card goes. The
  /// panel has room for its paws below the card until it is back on its button.
  private func letBeClosed(_ out: Out, _ isClosing: Bool, by content: CardContent) {
    let model = out.model, last = model.stage.closing, size = model.stage.size
    guard isClosing ? last == nil : last == .comes || last == .pulls else { return }
    if isClosing { out.panel.setFrame(frame(for: size, at: model.place, isMoving: true), display: true) }
    model.close(isClosing ? .comes : last != .pulls ? nil : content.isCard ? .caught : .folds)
    closing?.cancel()
    closing = Task {
      try? await clock.sleep(for: .seconds(isClosing ? CardMotion.arrival : CardMotion.caught))
      guard !Task.isCancelled, self.out?.panel === out.panel else { return }
      model.close(isClosing ? .pulls : nil)
      if !isClosing, model.stage.size == size { fit(out) }
    }
  }

  /// What the person presses, or asks for with two fingers. The card shows an answer as taken before it goes on: the rules
  /// have had it by then, the panel hears of it later.
  func send(_ action: NotchCardsFeature.Action, isSwipe: Bool = false) {
    guard let store else { return }
    let last = store.open?.inSight, isDeaf = store.isDeaf
    store.send(action)
    // That a box was read the view says by itself, and a click too soon was meant for what is under the card.
    if case .boxRead = action {} else if !isDeaf { pointerMoved(isUsed: true) }
    guard store.open?.inSight != last, let model = out?.model else { return }
    if case let .buttonPressed(id, button) = action { model.take(button, of: id) }
    if isSwipe { model.ticks += 1 }
  }

  /// The panel's frame: the card's own, or with room for the edge on its way.
  private func frame(for size: CGSize, at place: CardPlace, isMoving: Bool = false) -> CGRect {
    let frame = place.frame(for: CGSize(width: size.width, height: size.height + (isMoving ? CardMotion.overshoot : 0)))
    #if DEBUG
      if WindowController.shared.isOffscreenQA { return QA.offscreen(frame) }
    #endif
    return frame
  }

  /// `completion` comes once the last of it is still. A QA run that shows nothing doesn't animate either.
  private func animate(_ animation: Animation, _ change: () -> Void, completion: @escaping () -> Void) {
    guard WindowController.shared.isOffscreenQA else {
      withAnimation(animation, completionCriteria: .removed, change, completion: completion)
      return
    }
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
    completion()
  }

  private func announce(_ content: CardContent) {
    AccessibilityNotification.Announcement(content.title).post()
  }

  // MARK: - The pointer

  /// Until then clicks go through the panel: what comes by itself may come over the thing they are meant for. In a
  /// visible QA run the pointer always passes, as through its window.
  private func takeClicks(after time: Duration) {
    guard let out else { return }
    letClicksThrough(out)
    // One that takes another's place has a time of its own.
    untilClicks?.cancel()
    untilClicks = Task {
      try? await clock.sleep(for: time)
      guard !Task.isCancelled, self.out?.panel === out.panel else { return }
      out.panel.ignoresMouseEvents = WindowController.shared.isQAVisible
      pointerMoved()
    }
  }

  /// From now on; but an answer just given takes the second of two quick clicks as well, for as long as it stays.
  private func letClicksThrough(_ out: Out) {
    let wait = out.model.stage.wait
    guard wait > 0 else { return out.panel.ignoresMouseEvents = true }
    Task {
      try? await clock.sleep(for: .seconds(wait))
      out.panel.ignoresMouseEvents = true
    }
  }

  /// The pointer came to the panel or left it, or may have. Its place decides, not who saw it: the notch and its ears
  /// have a panel of their own over the card, and the pointer there is on the card too. `isUsed`: he clicks or scrolls with
  /// it, also where it lay; over a line that is meant for what is under it.
  func pointerMoved(isUsed: Bool = false) {
    guard let store, let out else { return }
    if pointerNow != restingPointer || isUsed && out.isCard { restingPointer = nil }
    let isInside = restingPointer == nil && isPointer(in: out.panel.frame)
    if isInside != store.isPointerInside { store.send(.pointerChanged(isInside: isInside)) }
  }

  /// Whether the pointer is where the next card or line would stand. Asked four times a second while one waits, so it is
  /// laid out only with the pointer near, and once.
  func isPlaceTaken() -> Bool {
    guard let store, let content = CardContent(nextIn: store.state), let (place, _) = findPlace(),
      isPointer(in: place.frame(for: CGSize(width: place.cardWidth, height: CardMetrics.maxHeight)))
    else { return false }
    if nextSize?.content != content || nextSize?.place != place {
      nextSize = (content, place, content.size(at: place))
    }
    return nextSize.map { isPointer(in: place.frame(for: $0.size)) } ?? false
  }

  private var pointerNow: CGPoint {
    #if DEBUG
      if QA.isActive { return qaPointer }
    #endif
    return pointer()
  }

  private func isPointer(in frame: CGRect) -> Bool {
    #if DEBUG
      if QA.isActive { return qaIsPointerInPlace }
    #endif
    // Unlike CGRect, this counts the top edge in, where a pointer pushed against the notch sits.
    return NSMouseInRect(pointer(), frame, false)
  }

  // MARK: - Panels

  /// It takes the keyboard only while the person writes, and the first click wherever it lands.
  static func makePanel(
    model: CardPanelModel, send: @escaping (NotchCardsFeature.Action) -> Void,
    onSwipe: ((NotchCardsFeature.Action) -> Void)? = nil, onPointer: @escaping (_ isUsed: Bool) -> Void
  ) -> VortexPanel {
    let root = CardRootView()
    root.onHoverChanged = { _ in onPointer(false) }
    root.onPointerMoved = { [weak root] point in
      model.movePointer(to: point, in: root?.bounds.width ?? 0)
      onPointer(false)
    }
    let panel = VortexPanel(
      acceptsKey: false, takesFirstClick: true, root: root, content: CardPanelView(model: model, send: send)
    )
    var swipe = Swipe()
    panel.onScroll = { [unowned root] event in
      onPointer(true)
      guard !root.scrollsSideways(at: event.locationInWindow) else { return }
      let step = swipe.step(event.phase, by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
      if let step { (onSwipe ?? send)(step < 0 ? .previousPressed : .nextPressed) }
    }
    panel.onEscape = { send(.writingEnded) }
    panel.onKeyboardLost = { send(.writingEnded) }
    return panel
  }
}

extension NSView {
  /// Whether something wider than its frame, as a sample, lies at this point of the window: there two fingers move that.
  fileprivate func scrollsSideways(at point: CGPoint) -> Bool {
    guard let scroll = self as? NSScrollView, let all = scroll.documentView else {
      return subviews.contains { $0.scrollsSideways(at: point) }
    }
    return all.frame.width > scroll.contentView.bounds.width + 1 && scroll.bounds.contains(scroll.convert(point, from: nil))
  }
}

/// Under a card's views: hears the pointer.
private final class CardRootView: HoverTrackingView {
  /// Where the pointer is, from the top left corner; nil once it has gone.
  var onPointerMoved: ((CGPoint?) -> Void)?

  override var trackingOptions: NSTrackingArea.Options {
    super.trackingOptions.union(.mouseMoved)
  }

  override func mouseMoved(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    onPointerMoved?(CGPoint(x: point.x, y: bounds.height - point.y))
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    onPointerMoved?(nil)
  }
}

/// Two fingers sideways turn the card: once for a gesture, however far it goes, never from the momentum after it, whose
/// events have no phase, and never while they scroll up and down.
struct Swipe {
  /// How far the fingers go before the card turns.
  private static let distance: CGFloat = 30
  private var travelled = CGSize.zero
  private var hasTurned = false

  /// The turn this event makes: 1 to the next request, −1 to the one before.
  mutating func step(_ phase: NSEvent.Phase, by delta: CGSize) -> Int? {
    if phase == .began { self = Swipe() }
    guard phase == .began || phase == .changed, !hasTurned else { return nil }
    travelled.width += delta.width
    travelled.height += abs(delta.height)
    guard abs(travelled.width) >= Self.distance, abs(travelled.width) > travelled.height else { return nil }
    hasTurned = true
    // The content follows the fingers: to the left, and the next one comes from the right.
    return travelled.width < 0 ? 1 : -1
  }
}

#if DEBUG
  // MARK: - QA mode

  extension CardController {
    /// What is out, for `snapshot window=card`.
    var qaPanel: NSWindow? { out?.panel }
    /// Where the one who waits is as he closes it.
    var qaClosing: CardStage.Closing? { out?.model.stage.closing }

    /// Where the pretended pointer is: on what is out, or where the next would stand, or away from both.
    func qaMovePointer(isInPlace: Bool) {
      qaIsPointerInPlace = isInPlace
      qaPointer.x += 1
      pointerMoved()
    }

    /// It rests on a point of the card, from its top left corner: what lies there shows it.
    func qaPoint(at point: CGPoint) {
      guard let model = out?.model else { return }
      model.movePointer(to: point, in: model.stage.size.width)
    }
  }
#endif
