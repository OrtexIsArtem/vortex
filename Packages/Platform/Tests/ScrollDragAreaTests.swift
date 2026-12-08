import AppKit
import Testing

@testable import VortexPlatform

/// Pinches sent straight to the view, as AppKit sends them to the view under the fingers.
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

  /// The area takes a pinch itself, each step as a factor: SwiftUI's own pinch, on the map under it, rarely heard one.
  @Test
  func aPinchReachesTheAreaAsAFactorPerStep() throws {
    var factors: [CGFloat] = []
    view.onMagnify = { factor, _ in factors.append(factor) }
    view.magnify(with: try pinch(0.25))
    view.magnify(with: try pinch(-0.5))
    #expect(factors == [1.25, 0.5])
  }

  /// An area with nothing to zoom, such as the timer's drum, lets a pinch go on to what is behind it.
  @Test
  func withoutAZoomAPinchGoesOn() throws {
    let behind = PinchSpy()
    view.nextResponder = behind
    view.magnify(with: try pinch(0.25))
    #expect(behind.pinches == 1)
  }
}

private final class PinchSpy: NSResponder {
  var pinches = 0

  override func magnify(with event: NSEvent) {
    pinches += 1
  }
}
