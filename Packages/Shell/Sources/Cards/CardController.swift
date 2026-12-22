import AppKit
import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Draws what is out at the closed notch (NotchCardsFeature): a card, or a line of news, each time in a new panel that
/// grows out of the notch right below its ears, or drops under the menu bar icon on a display without one. A new panel
/// can't be stuck on another Space (`VortexPanel.replacement`).
///
/// It only draws the feature's state and reports the pointer; the views send what the person presses.
@MainActor
final class CardController {
  static let shared = CardController()

  /// A panel that is out, and what it was brought out for.
  private struct Out {
    let shown: NotchCardsFeature.Shown
    let place: CardPlace
    let panel: VortexPanel
    let model: CardPanelModel
  }

  private var store: StoreOf<NotchCardsFeature>?
  private var changes: ObserveToken?
  private var out: Out?
  /// Whether the pointer is on the panel, as the feature last heard; nil: it hasn't heard of this panel yet.
  private var isPointerInside: Bool?
  #if DEBUG
    private var qaIsPointerInPlace = false
  #endif
  private var emit: (CardPanelEvent) -> Void = { _ in }
  private var finishEvents: () -> Void = {}
  private let findPlace: @MainActor () -> (place: CardPlace, ears: NSWindow?)?
  private let pointer: @MainActor () -> CGPoint

  /// Where a card stands and where the pointer is; a test has its own.
  init(
    place: @escaping @MainActor () -> (place: CardPlace, ears: NSWindow?)? = { WindowController.shared.cardPlace() },
    pointer: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation }
  ) {
    findPlace = place
    self.pointer = pointer
  }

  /// Call once at launch.
  func install(store: StoreOf<NotchCardsFeature>) {
    self.store = store
    changes = observe { [weak self] in self?.redraw() }
  }

  /// Events for the feature. A new stream ends the previous one.
  func events() -> AsyncStream<CardPanelEvent> {
    let (stream, continuation) = AsyncStream.makeStream(of: CardPanelEvent.self)
    finishEvents()
    emit = { continuation.yield($0) }
    finishEvents = { continuation.finish() }
    return stream
  }

  // MARK: - Coming and going

  /// Brings out what the state shows now, whenever it was asked to: a newer change may have been heard before.
  func present(isCalled: Bool) {
    guard let store, let shown = store.shown, let content = CardContent(store.state),
      let (place, ears) = findPlace()
    else { return }
    let last = out
    let size = content.size(at: place)
    let model = CardPanelModel(content: content, size: size, notch: place.cutout(width: size.width))
    let panel = Self.makePanel(model: model, send: { store.send($0) }, onPointer: { [weak self] in self?.pointerMoved() })
    let out = Out(shown: shown, place: place, panel: panel, model: model)
    self.out = out
    isPointerInside = nil
    panel.setFrame(frame(for: size, at: place), display: true)
    if let ears {
      panel.order(.below, relativeTo: ears.windowNumber)
    } else {
      panel.orderFrontRegardless()
    }
    last.map(close)
    // Once a panel has let clicks through, macOS gives it also those beside its outline: one that was called never does.
    if !isCalled || WindowController.shared.isQAVisible { takeClicks(after: .milliseconds(500)) }
    pointerMoved()
    if content.id != last?.model.content.id { announce(content) }

    // Grows on the next run loop turn, after the notch's outline has been drawn once.
    Task {
      guard self.out?.panel === panel else { return }
      animate(WindowMotion.opening) {
        model.isExpanded = true
      } completion: {
        // Out of the notch it has no shadow, as the window has none; under the menu bar icon the shadow lifts it.
        guard self.out?.panel === panel, place.notch == nil else { return }
        panel.hasShadow = true
        panel.invalidateShadow()
      }
    }
  }

  func dismiss() {
    // Something else has come out since: its panel takes this one's place.
    guard let out, store?.shown == nil else { return }
    self.out = nil
    close(out)
    // The pointer may rest on the notch: that opens nothing by itself.
    WindowController.shared.resetNotchHover()
  }

  /// The outline goes back into the notch, then its panel. On its way it takes no clicks.
  private func close(_ out: Out) {
    out.panel.ignoresMouseEvents = true
    out.panel.hasShadow = false
    animate(WindowMotion.closing) {
      out.model.isExpanded = false
    } completion: {
      out.panel.close()
    }
  }

  /// What is out changed: the next request slides in and the outline follows its height, its top edge in place. The panel
  /// has room for both while they move.
  private func redraw() {
    guard let store, let content = CardContent(store.state), let out, out.shown == store.shown else { return }
    let (panel, model) = (out.panel, out.model)
    guard content != model.content else { return }
    if content.id != model.content.id { announce(content) }
    if case let (.card(page), .card(last)) = (content, model.content) {
      model.side = page.index < last.index ? -1 : 1
    }
    let size = content.size(at: out.place)
    let frame = frame(for: size, at: out.place)
    panel.setFrame(panel.frame.union(frame), display: true)
    animate(WindowMotion.opening) {
      model.content = content
      model.size = size
    } completion: {
      guard model.size == size else { return }
      panel.setFrame(frame, display: true)
      panel.invalidateShadow()
      // AppKit doesn't say so when a panel goes from under a still pointer.
      self.pointerMoved()
    }
  }

  private func frame(for size: CGSize, at place: CardPlace) -> CGRect {
    let frame = place.frame(for: size)
    #if DEBUG
      if WindowController.shared.isOffscreenQA { return QA.offscreen(frame) }
    #endif
    return frame
  }

  /// A QA run that shows nothing doesn't animate either.
  private func animate(_ animation: Animation, _ change: () -> Void, completion: @escaping () -> Void) {
    guard WindowController.shared.isOffscreenQA else {
      withAnimation(animation, change, completion: completion)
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
    guard let panel = out?.panel else { return }
    panel.ignoresMouseEvents = true
    Task {
      try? await Task.sleep(for: time)
      guard out?.panel === panel else { return }
      panel.ignoresMouseEvents = WindowController.shared.isQAVisible
      pointerMoved()
    }
  }

  /// The pointer came to the panel or left it, or may have. Its place decides, not who saw it: the notch and its ears
  /// have a panel of their own over the card, and the pointer there is on the card too.
  func pointerMoved() {
    guard let out else { return }
    let isInside = isPointer(in: out.panel.frame)
    guard isInside != isPointerInside else { return }
    isPointerInside = isInside
    emit(.pointerChanged(isInside: isInside))
  }

  /// Whether the pointer is where the next card or line would stand. Asked four times a second while one waits, so it is
  /// laid out only with the pointer near.
  func isPlaceTaken() -> Bool {
    guard let store, let next = CardContent(nextIn: store.state), let (place, _) = findPlace(),
      isPointer(in: place.frame(for: CGSize(width: place.cardWidth, height: CardMetrics.maxHeight)))
    else { return false }
    return isPointer(in: place.frame(for: next.size(at: place)))
  }

  private func isPointer(in frame: CGRect) -> Bool {
    #if DEBUG
      if QA.isActive { return qaIsPointerInPlace }
    #endif
    // Unlike CGRect, this counts the top edge in, where a pointer pushed against the notch sits.
    return NSMouseInRect(pointer(), frame, false)
  }

  // MARK: - Panels

  /// It never takes the keyboard, and takes the first click wherever it lands.
  static func makePanel(
    model: CardPanelModel, send: @escaping (NotchCardsFeature.Action) -> Void, onPointer: @escaping () -> Void
  ) -> VortexPanel {
    let root = CardRootView()
    root.onHoverChanged = { _ in onPointer() }
    root.onSwipe = { step in send(step < 0 ? .previousPressed : .nextPressed) }
    return VortexPanel(
      acceptsKey: false, takesFirstClick: true, root: root, content: CardPanelView(model: model, send: send)
    )
  }
}

/// Under a card's views: hears the pointer, and two fingers sideways.
private final class CardRootView: HoverTrackingView {
  /// 1 to the next request, −1 to the one before.
  var onSwipe: ((Int) -> Void)?
  private var swipe = Swipe()

  override func scrollWheel(with event: NSEvent) {
    let step = swipe.step(event.phase, by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
    if let step { onSwipe?(step) }
  }
}

/// Two fingers sideways turn the card: once for a gesture, however far it goes, and never from the momentum after it, whose
/// events have no phase.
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
    travelled.height += delta.height
    guard abs(travelled.width) >= Self.distance, abs(travelled.width) > abs(travelled.height) else { return nil }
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

    /// Where the pretended pointer is: on what is out, or where the next would stand, or away from both.
    func qaMovePointer(isInPlace: Bool) {
      qaIsPointerInPlace = isInPlace
      pointerMoved()
    }
  }
#endif
