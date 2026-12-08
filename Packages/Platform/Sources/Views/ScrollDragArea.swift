import AppKit
import SwiftUI

/// Two fingers on the trackpad or the mouse wheel over a `ScrollDragArea`.
public struct ScrollDelta: Equatable, Sendable {
  /// How far the content under the pointer should move, positive to the right and down, with the user's scroll
  /// direction setting applied.
  public var x: CGFloat
  public var y: CGFloat
  /// From a trackpad or a Magic Mouse, in points; otherwise from a mouse wheel, about one line per notch.
  public var isPrecise: Bool
  /// The fingers just touched down.
  public var beginsGesture: Bool
  /// The fingers have lifted and the scroll coasts on.
  public var isMomentum: Bool

  public init(x: CGFloat, y: CGFloat, isPrecise: Bool, beginsGesture: Bool = false, isMomentum: Bool = false) {
    self.x = x
    self.y = y
    self.isPrecise = isPrecise
    self.beginsGesture = beginsGesture
    self.isMomentum = isMomentum
  }
}

/// What happens on a `ScrollDragArea`. Points are in the area's own coordinates, from its top left corner.
public enum ScrollDragEvent: Equatable, Sendable {
  case scrolled(ScrollDelta)
  case pressed(CGPoint)
  case dragged(CGPoint)
  case released(CGPoint)
}

/// The surface of a control that turns by scrolling or dragging, such as the timer's drum. Lay it over the control's
/// drawing. A press counts as `OutsideActivity` until it is released, so a drag that leaves the window does not
/// close it; released outside the window, it holds on for a moment more, to come back to the window. AppKit-backed:
/// SwiftUI on macOS 14 has no scroll events outside a scroll view.
public struct ScrollDragArea: NSViewRepresentable {
  private let help: String?
  private let onMagnify: (@MainActor (CGFloat, CGPoint) -> Void)?
  private let onEvent: @MainActor (ScrollDragEvent) -> Void

  /// `help` shows as a tooltip: SwiftUI's `help` on the views under the area never shows through it.
  /// `onMagnify` takes a trackpad pinch, each step as a factor and where the fingers are: SwiftUI's own pinch on the
  /// views under the area rarely hears one through it. Without it, a pinch goes on to what is behind the area.
  public init(
    help: String? = nil,
    onMagnify: (@MainActor (CGFloat, CGPoint) -> Void)? = nil,
    onEvent: @escaping @MainActor (ScrollDragEvent) -> Void
  ) {
    self.help = help
    self.onMagnify = onMagnify
    self.onEvent = onEvent
  }

  public func makeNSView(context: Context) -> ScrollDragView {
    let view = ScrollDragView()
    updateNSView(view, context: context)
    return view
  }

  public func updateNSView(_ view: ScrollDragView, context: Context) {
    view.onEvent = onEvent
    view.onMagnify = onMagnify
    // Set again, even to the same text, the tooltip would start over at every change of the control.
    if view.toolTip != help { view.toolTip = help }
  }
}

public final class ScrollDragView: NSView {
  var onEvent: @MainActor (ScrollDragEvent) -> Void = { _ in }
  /// Each step of a pinch, as a factor, and where the fingers are; nil lets a pinch go on.
  var onMagnify: (@MainActor (CGFloat, CGPoint) -> Void)?

  private var isPressed = false {
    didSet {
      guard isPressed != oldValue else { return }
      if isPressed {
        OutsideActivity.shared.begin()
      } else {
        releaseWatch?.cancel()
        releaseWatch = nil
        OutsideActivity.shared.end()
      }
    }
  }
  private var releaseWatch: Task<Void, Never>?
  /// How long a drag released outside the window keeps it open, so the pointer can come back to it.
  private static let holdAfterOutsideRelease: Duration = .milliseconds(1500)

  override public var isFlipped: Bool { true }

  /// The window may not be key: a window opened by hovering the notch leaves the keyboard to the app in front.
  override public func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override public func scrollWheel(with event: NSEvent) {
    onEvent(.scrolled(ScrollDelta(
      x: event.scrollingDeltaX,
      y: event.scrollingDeltaY,
      isPrecise: event.hasPreciseScrollingDeltas,
      beginsGesture: event.phase.contains(.began) || event.phase.contains(.mayBegin),
      isMomentum: !event.momentumPhase.isEmpty
    )))
  }

  /// A step's `magnification` is its change of scale: 0.25 makes what's under the fingers a quarter larger.
  override public func magnify(with event: NSEvent) {
    guard let onMagnify else {
      super.magnify(with: event)
      return
    }
    onMagnify(1 + event.magnification, point(of: event))
  }

  override public func mouseDown(with event: NSEvent) {
    // A press during the hold after the last one carries on from it.
    releaseWatch?.cancel()
    isPressed = true
    watchForLostRelease()
    onEvent(.pressed(point(of: event)))
  }

  override public func mouseDragged(with event: NSEvent) {
    onEvent(.dragged(point(of: event)))
  }

  override public func mouseUp(with event: NSEvent) {
    onEvent(.released(point(of: event)))
    guard let window, !NSMouseInRect(NSEvent.mouseLocation, window.frame, false) else {
      isPressed = false
      return
    }
    releaseWatch?.cancel()
    releaseWatch = Task { @MainActor [weak self] in
      try? await Task.sleep(for: Self.holdAfterOutsideRelease)
      guard let self, !Task.isCancelled else { return }
      self.isPressed = false
    }
  }

  /// Taken off screen in the middle of a press, it gets no release: the press ends here.
  override public func viewWillMove(toWindow newWindow: NSWindow?) {
    if newWindow == nil { isPressed = false }
    super.viewWillMove(toWindow: newWindow)
  }

  /// A release can also be lost when the window is hidden in the middle of a press, by the shortcut for one. Held on
  /// to, the press would keep the window open for good: it ends once no button is down any more.
  private func watchForLostRelease() {
    releaseWatch = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(500))
        guard let self, !Task.isCancelled else { return }
        if NSEvent.pressedMouseButtons & 1 == 0 {
          self.isPressed = false
          return
        }
      }
    }
  }

  private func point(of event: NSEvent) -> CGPoint {
    convert(event.locationInWindow, from: nil)
  }
}
