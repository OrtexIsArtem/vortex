import AppKit
import Testing

@testable import VortexPlatform

/// Pinches as the app gets them, for the window the view fills.
@MainActor
struct ScrollDragAreaTests {
  let view = ScrollDragView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))

  /// One step of a trackpad pinch, built as the trackpad's own events are and never posted: CGEvent fields 55 (the
  /// type, a gesture), 110 (its kind, zoom), 113 (the change) and 132 (the phase, 2 for one under way).
  func pinch(_ magnification: Double) throws -> NSEvent {
    let event = try #require(CGEvent(source: nil))
    try event.setIntegerValueField(#require(CGEventField(rawValue: 55)), value: 29)
    try event.setIntegerValueField(#require(CGEventField(rawValue: 110)), value: 8)
    try event.setDoubleValueField(#require(CGEventField(rawValue: 113)), value: magnification)
    try event.setIntegerValueField(#require(CGEventField(rawValue: 132)), value: 2)
    let pinch = try #require(NSEvent(cgEvent: event))
    try #require(pinch.type == .magnify)
    return pinch
  }

  /// A window `view` fills, as the tab's map fills its part of the notch's panel.
  func window(filledBy view: NSView) -> NSWindow {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    window.contentView = view
    return window
  }

  /// AppKit never hands a pinch over the area to the area, in the notch's panel: the app gets it, for the area's window,
  /// under the fingers the area, and no view's `magnify(with:)` hears of it. So the area takes it from the app's events,
  /// each step as a factor.
  @Test
  func aPinchOverTheAreaIsTheAreasAsAFactorPerStep() throws {
    let window = window(filledBy: view)
    var factors: [CGFloat] = []
    view.onMagnify = { factor, _ in factors.append(factor) }
    #expect(view.takesPinch(try pinch(0.25), in: window, at: CGPoint(x: 150, y: 100)))
    #expect(view.takesPinch(try pinch(-0.5), in: window, at: CGPoint(x: 150, y: 100)))
    #expect(factors == [1.25, 0.5])
  }

  /// A pinch for another window or past the area's edge goes on as AppKit sends it, and so does every pinch on an area
  /// with nothing to zoom, such as the timer's drum.
  @Test
  func otherPinchesGoOn() throws {
    let window = window(filledBy: view)
    let other = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    var factors: [CGFloat] = []
    view.onMagnify = { factor, _ in factors.append(factor) }
    #expect(!view.takesPinch(try pinch(0.25), in: other, at: CGPoint(x: 150, y: 100)))
    #expect(!view.takesPinch(try pinch(0.25), in: window, at: CGPoint(x: 400, y: 100)))
    view.onMagnify = nil
    #expect(!view.takesPinch(try pinch(0.25), in: window, at: CGPoint(x: 150, y: 100)))
    #expect(factors.isEmpty)
  }
}
