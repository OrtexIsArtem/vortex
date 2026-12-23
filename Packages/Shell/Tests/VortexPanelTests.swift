import AppKit
import SwiftUI
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// A panel stuck on another Space is replaced by a new one (`VortexPanel.replacement`): the new panel takes the old
/// one's content as it is and is set up the same way.
@MainActor
struct VortexPanelTests {
  @Test func replacementTakesTheContentAndTheSetup() {
    let root = NSView()
    let old = VortexPanel(acceptsKey: true, root: root, content: Color.clear)
    var escapes = 0
    old.onEscape = { escapes += 1 }
    var attachedChanges = 0
    old.onAttachedWindowsChanged = { attachedChanges += 1 }
    // Not the default, so the test sees it copied (a visible QA run's window lets the pointer through).
    old.ignoresMouseEvents = true
    old.hasShadow = true
    old.setFrame(CGRect(x: 100, y: 200, width: 700, height: 440), display: false)
    let hosting = root.subviews.first

    let new = old.replacement()

    #expect(new !== old)
    #expect(new.contentView === root)
    #expect(root.subviews.first === hosting)
    #expect(hosting is NSHostingView<Color>)
    #expect(old.contentView !== root)
    #expect(new.frame == CGRect(x: 100, y: 200, width: 700, height: 440))
    #expect(new.level == .vortex)
    #expect(new.collectionBehavior == old.collectionBehavior)
    #expect(new.collectionBehavior.contains(.canJoinAllSpaces))
    #expect(new.styleMask == old.styleMask)
    #expect(new.ignoresMouseEvents)
    #expect(new.hasShadow)
    #expect(new.canBecomeKey)
    new.cancelOperation(nil)
    #expect(escapes == 1)
    NotificationCenter.default.post(name: NSWindow.willBeginSheetNotification, object: new)
    #expect(attachedChanges == 1)
  }

  /// The keyboard may have gone by itself, to a window that came in front of the panel: that stays in front.
  @Test func aPanelWithoutTheKeyboardStaysWhereItIs() {
    let panel = VortexPanel(acceptsKey: true, root: NSView(), content: Color.clear)
    panel.giveKeyboardBack { _ in Issue.record("It came in anew") }
    #expect(!panel.canBecomeKey)
  }

  /// The main window takes the first click wherever it lands, as a window opened by hover hasn't the keyboard: SwiftUI's
  /// own hosting view takes it only over a button, so a click or a hold on a widget on Home only gave the window the
  /// keyboard. What AppKit asks before it hands a first click over: whether the view under the pointer takes it. A
  /// sidebar icon, a button, takes it as before; a Clipboard row or a Shelf tile (`DragSourceArea`) and the Timer's drum
  /// (`ScrollDragArea`) answer for themselves, yes, in either panel. The other panels keep SwiftUI's own answer.
  @Test func theMainWindowTakesTheFirstClickWhereverItLands() async throws {
    let content = HStack(spacing: 0) {
      Button {} label: { Color.gray.frame(width: 100, height: 100) }.buttonStyle(.plain)
      Color.blue.frame(width: 100, height: 100).onTapGesture {}
      DragSourceArea(items: { [] }).frame(width: 100, height: 100)
      ScrollDragArea { _ in }.frame(width: 100, height: 100)
    }
    func panel(takesFirstClick: Bool) -> VortexPanel {
      let root = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 100))
      let panel = VortexPanel(acceptsKey: true, takesFirstClick: takesFirstClick, root: root, content: content)
      panel.setFrame(CGRect(x: -20_000, y: -20_000, width: 400, height: 100), display: false)
      panel.orderFrontRegardless()
      return panel
    }
    let main = panel(takesFirstClick: true)
    let other = panel(takesFirstClick: false)
    defer {
      main.orderOut(nil)
      other.orderOut(nil)
    }
    try await Task.sleep(for: .milliseconds(300))
    /// Whether the view under a press `x` points from the left takes it as the first click.
    func takesFirstClick(_ panel: VortexPanel, at x: CGFloat) throws -> Bool {
      let point = CGPoint(x: x, y: 50)
      let event = try #require(NSEvent.mouseEvent(
        with: .leftMouseDown, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
      ))
      let hit = try #require(panel.contentView?.hitTest(point))
      return hit.acceptsFirstMouse(for: event)
    }
    // A sidebar icon, a widget's spot, a Clipboard row or a Shelf tile, the Timer's drum.
    #expect(try [50, 150, 250, 350].map { try takesFirstClick(main, at: $0) } == [true, true, true, true])
    #expect(try [50, 150, 250, 350].map { try takesFirstClick(other, at: $0) } == [true, false, true, true])
  }

  /// A popover's window, which AppKit attaches as a child window, and a sheet are attached to the panel while they show,
  /// and the panel says so each time.
  @Test func childWindowsAndSheetsAreAttached() {
    let panel = VortexPanel(acceptsKey: true, root: NSView(), content: Color.clear)
    var changes = 0
    panel.onAttachedWindowsChanged = { changes += 1 }
    // Never ordered in: a child of a panel that never showed doesn't show either.
    let popover = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)

    panel.addChildWindow(popover, ordered: .above)
    #expect(panel.attachedWindows == 1)
    #expect(changes == 1)
    panel.removeChildWindow(popover)
    #expect(panel.attachedWindows == 0)
    #expect(changes == 2)

    // However a sheet shows and goes, AppKit says so before it lists it.
    NotificationCenter.default.post(name: NSWindow.willBeginSheetNotification, object: panel)
    #expect(panel.attachedWindows == 1)
    NotificationCenter.default.post(name: NSWindow.didEndSheetNotification, object: panel)
    #expect(panel.attachedWindows == 0)
    #expect(changes == 4)

    // Another window's sheet is not this panel's.
    NotificationCenter.default.post(name: NSWindow.willBeginSheetNotification, object: popover)
    #expect(panel.attachedWindows == 0)
    #expect(changes == 4)
  }

  @Test func replacementKeepsTheKeyboardFocus() {
    let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
    let focusable = FocusableView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    root.addSubview(focusable)
    let old = VortexPanel(acceptsKey: true, root: root, content: Color.clear)
    #expect(old.makeFirstResponder(focusable))

    let new = old.replacement()

    #expect(new.firstResponder === focusable)
  }

  @Test func replacementKeepsTheFocusOnATextFieldBeingEdited() {
    let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
    let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 200, height: 24))
    root.addSubview(field)
    let old = VortexPanel(acceptsKey: true, root: root, content: Color.clear)
    #expect(old.makeFirstResponder(field))
    // Editing hands the focus to the window's field editor, whose delegate is the field.
    #expect((old.firstResponder as? NSText)?.delegate === field)

    let new = old.replacement()

    #expect((new.firstResponder as? NSText)?.delegate === field || new.firstResponder === field)
  }

  @Test func replacementOfAPanelThatTakesNoKeysTakesNone() {
    let old = VortexPanel(acceptsKey: false, root: NSView(), content: Color.clear)
    #expect(!old.replacement().canBecomeKey)
  }
}

private final class FocusableView: NSView {
  override var acceptsFirstResponder: Bool { true }
}
