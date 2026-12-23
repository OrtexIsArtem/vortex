import AppKit
import Quartz
import SwiftUI
import VortexCore
import VortexPlatform

/// Borderless panel that floats above the menu bar on every Space without activating the app.
final class VortexPanel: NSPanel {
  var onEscape: (() -> Void)?
  /// Called whenever a window attaches to this one or goes (`attachedWindows`).
  var onAttachedWindowsChanged: (() -> Void)?
  /// Hears two fingers before the views do: one that scrolls keeps them to itself.
  var onScroll: ((NSEvent) -> Void)?
  /// Whether it may take the keyboard: a card may only while the person writes on it.
  private(set) var acceptsKey: Bool
  /// The keyboard has gone from it. Only a card hears of it: it borrows the keyboard from the app in front.
  var onKeyboardLost: (() -> Void)?
  /// Sheets begun on this panel and not ended yet: AppKit says a sheet begins before it lists it in `sheets`.
  private var sheetCount = 0

  /// Windows attached to this one, which show with it and may reach past its frame: child windows, as every popover's
  /// is, and sheets.
  var attachedWindows: Int { (childWindows?.count ?? 0) + sheetCount }

  /// A panel showing SwiftUI `content` inside the AppKit `root` view. With `takesFirstClick`, as the main window has it,
  /// a click acts wherever it lands while the panel hasn't the keyboard yet, as after opening by hover; SwiftUI's own
  /// hosting view takes such a click only over a button.
  convenience init<Content: View>(acceptsKey: Bool, takesFirstClick: Bool = false, root: NSView, content: Content) {
    let hosting = takesFirstClick ? FirstClickHostingView(rootView: content) : NSHostingView(rootView: content)
    hosting.sizingOptions = []
    hosting.autoresizingMask = [.width, .height]
    root.addSubview(hosting)
    self.init(acceptsKey: acceptsKey, root: root)
    hosting.frame = root.bounds
  }

  /// A panel showing `root` with whatever it holds already.
  private init(acceptsKey: Bool, root: NSView) {
    self.acceptsKey = acceptsKey
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isFloatingPanel = true
    hidesOnDeactivate = false
    level = .vortex
    collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    isMovable = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    contentView = root
    // However a sheet shows and goes, even ordered out without `endSheet`, the panel says so.
    for name in [NSWindow.willBeginSheetNotification, NSWindow.didEndSheetNotification] {
      NotificationCenter.default.addObserver(self, selector: #selector(sheetBeganOrEnded), name: name, object: self)
    }
  }

  /// A new panel set up as this one, holding this one's content view, which this one gives up: the views inside, their
  /// SwiftUI state, their callbacks and the keyboard focus move as they are.
  ///
  /// macOS sometimes keeps a panel that joins all Spaces on one full-screen Space only, until that Space goes: ordered
  /// in from another Space, it shows there, out of sight. Nothing set on the panel brings it back (its collection
  /// behavior, level, ordering out and in), while a new window joins all Spaces again.
  func replacement() -> VortexPanel {
    let focused = focusedView
    let root = contentView ?? NSView()
    contentView = NSView()
    let panel = VortexPanel(acceptsKey: acceptsKey, root: root)
    panel.onEscape = onEscape
    panel.onAttachedWindowsChanged = onAttachedWindowsChanged
    panel.onScroll = onScroll
    panel.ignoresMouseEvents = ignoresMouseEvents
    panel.hasShadow = hasShadow
    panel.setFrame(frame, display: false)
    if let focused, focused.isDescendant(of: root) {
      panel.makeFirstResponder(focused)
    }
    return panel
  }

  /// The view with the keyboard focus: for a text field being edited, the field rather than its field editor.
  private var focusedView: NSView? {
    if let editor = firstResponder as? NSText, editor.isFieldEditor {
      return editor.delegate as? NSView
    }
    return firstResponder as? NSView
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  // AppKit attaches a popover's window here before it shows and takes it off as it starts to close; a child window
  // ordered out comes off too.
  override func addChildWindow(_ child: NSWindow, ordered place: NSWindow.OrderingMode) {
    super.addChildWindow(child, ordered: place)
    onAttachedWindowsChanged?()
  }

  override func removeChildWindow(_ child: NSWindow) {
    super.removeChildWindow(child)
    onAttachedWindowsChanged?()
  }

  @objc private func sheetBeganOrEnded(_ notification: Notification) {
    sheetCount = max(0, sheetCount + (notification.name == NSWindow.willBeginSheetNotification ? 1 : -1))
    onAttachedWindowsChanged?()
  }

  override var canBecomeKey: Bool {
    #if DEBUG
      // A QA run's panels never take the keyboard (VortexPlatform's `QA.allowsKeyWindows`).
      guard QA.allowsKeyWindows else { return false }
    #endif
    return acceptsKey
  }
  override var canBecomeMain: Bool { false }

  override func sendEvent(_ event: NSEvent) {
    if event.type == .scrollWheel { onScroll?(event) }
    super.sendEvent(event)
  }

  override func cancelOperation(_ sender: Any?) {
    onEscape?()
  }

  override func resignKey() {
    super.resignKey()
    onKeyboardLost?()
  }

  /// The person writes here from now on: the keyboard comes, and the app in front stays there.
  func takeKeyboard() {
    acceptsKey = true
    makeKey()
  }

  /// macOS takes the keyboard back only from a panel that goes: `orderIn` brings it back at once, so it isn't missed for a
  /// single frame, and the app in front has the keyboard again. Without the keyboard it stays where it is.
  func giveKeyboardBack(orderIn: (VortexPanel) -> Void) {
    acceptsKey = false
    guard isKeyWindow else { return }
    orderOut(nil)
    orderIn(self)
  }

  // Quick Look looks for its controller in the responder chain of the window with keyboard focus,
  // always on the main thread.
  override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
    MainActor.assumeIsolated { QuickLook.shared.hasItems }
  }

  override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
    MainActor.assumeIsolated { QuickLook.shared.beginControl(panel) }
  }

  override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
    MainActor.assumeIsolated { QuickLook.shared.endControl(panel) }
  }

  /// The panel sends the standard editing shortcuts itself, and ⌘Q, which the main menu (`MainMenu`) doesn't have:
  /// AppKit asks the key window before the menu, so a press acts once.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    // With a borrowed keyboard the menu bar is another app's: ⌘Q and ⌘W are meant for that, and only give it back.
    if onKeyboardLost != nil, event.modifierFlags.contains(.command), ["q", "w"].contains(EditingShortcuts.latinKey(of: event)) {
      onEscape?()
      return true
    }
    if let action = EditingShortcuts.action(for: event), NSApp.sendAction(action, to: nil, from: self) {
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}

/// SwiftUI's hosting view, taking the first click in a window without the keyboard wherever it lands, as a button there
/// takes it: a click or a hold on a widget on Home, a tap on a row. Views made in AppKit inside, as a Clipboard row or
/// the Timer's drum, answer for themselves.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Reports when the pointer enters or leaves the view; clicks reach the views inside it.
class HoverTrackingView: NSView {
  var onHoverChanged: ((Bool) -> Void)?

  /// What the tracking area reports; a subclass adds what else it needs, such as `.mouseMoved`.
  var trackingOptions: NSTrackingArea.Options {
    [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
  }
  /// The tracking area without `.inVisibleRect`.
  var trackingRect: NSRect { .zero }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: trackingRect, options: trackingOptions, owner: self))
  }

  override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
  override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }
}

/// Covers the closed notch: reports hover, where the pointer is, clicks and files dragged onto it. It takes every
/// event inside its bounds, so the SwiftUI content below it stays purely visual.
final class NotchHitView: HoverTrackingView {
  /// A click, with its point in the view.
  var onClick: ((NSPoint) -> Void)?
  /// Where the pointer is, in the view: where it came in, and wherever it moves after that. Silent while hover is
  /// suppressed, so it never leads to an open that hover would not.
  var onPointerMoved: ((NSPoint) -> Void)?
  /// The pointer came in or moved here, even while hover is suppressed: the user is looking at the notch. It opens
  /// nothing.
  var onPointerPresent: (() -> Void)?
  var onFileDragEntered: (() -> Void)?
  /// How much of the view hangs below the notch, under what looks out of it: the pointer there isn't at the notch.
  var overhang: CGFloat = 0
  private var isHoverSuppressed = false

  override var trackingOptions: NSTrackingArea.Options {
    let options = super.trackingOptions.union(.mouseMoved)
    return overhang > 0 ? options.subtracting(.inVisibleRect) : options
  }

  override var trackingRect: NSRect {
    NSRect(x: bounds.minX, y: bounds.minY + overhang, width: bounds.width, height: bounds.height - overhang)
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    // Whatever the shelf takes: files, images and links from browsers, text.
    registerForDraggedTypes([.fileURL, .URL, .png, .tiff, .string])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  /// The window or a card has gone. Where the pointer rests on the notch, it counts as gone at once, so a hover that has
  /// begun opens nothing, and it counts again only once it has left. Elsewhere it counts from now on: nobody may have
  /// said that it left while the window lay over the notch.
  func resetHover(isPointerInside: Bool) {
    isHoverSuppressed = isPointerInside
    if isPointerInside { onHoverChanged?(false) }
    updateTrackingAreas()
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // The default test counts the top edge in, where a pointer pushed against the notch sits.
    super.hitTest(point) == nil ? nil : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseEntered(with event: NSEvent) {
    onPointerPresent?()
    guard !isHoverSuppressed else { return }
    // The point goes first, so the shell knows the ear before the hover can open the window (the delay may be 0).
    onPointerMoved?(convert(event.locationInWindow, from: nil))
    super.mouseEntered(with: event)
  }

  override func mouseMoved(with event: NSEvent) {
    onPointerPresent?()
    guard !isHoverSuppressed else { return }
    onPointerMoved?(convert(event.locationInWindow, from: nil))
  }

  override func mouseExited(with event: NSEvent) {
    isHoverSuppressed = false
    super.mouseExited(with: event)
  }

  override func mouseDown(with event: NSEvent) { onClick?(convert(event.locationInWindow, from: nil)) }

  /// Only a trigger to open the window: what is dragged lands in the tab that takes files, not here.
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    onFileDragEntered?()
    return []
  }
}
