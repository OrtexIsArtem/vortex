import AppKit
import SwiftUI
import Testing

@testable import VortexPlatform

/// A frame drawn with the mouse on a frozen screen, through AppKit as in the window: in a panel off every display that never
/// takes the keyboard.
@Suite(.timeLimit(.minutes(10)))
@MainActor
struct ScreenFramingTests {
  final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
  }

  final class Hosting<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }

  /// Points from the screen's top left corner, however the drag went: here up and to the left.
  @Test
  func aFrameDrawnBackwardsIsGivenFromItsTopLeftCorner() async throws {
    let context = try #require(CGContext(
      data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let screenshot = Screenshot(image: ScreenImage(cgImage: try #require(context.makeImage()), scale: 1), notch: nil, displayID: 1)
    let (drawn, draw) = AsyncStream.makeStream(of: String.self)
    _ = NSApplication.shared
    let panel = Panel(
      contentRect: CGRect(x: -20_000, y: -20_000, width: 200, height: 100), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false
    )
    panel.contentView = Hosting(
      rootView: ScreenFraming(
        screenshot, frame: nil, hint: Text(verbatim: "Frame"), escape: Text(verbatim: "Esc"),
        onChange: { draw.yield("change \($0)") }, onEnd: { draw.yield("end \($0)") }
      )
      .onAppear { draw.yield("shown") }
    )
    panel.orderFrontRegardless()
    defer { panel.orderOut(nil) }
    var said = drawn.makeAsyncIterator()
    #expect(await said.next() == "shown")
    for (type, x, y) in [
      (NSEvent.EventType.leftMouseDown, 150.0, 80.0), (.leftMouseDragged, 120, 60), (.leftMouseUp, 50, 30),
    ] {
      // AppKit counts from the bottom.
      let event = try #require(NSEvent.mouseEvent(
        with: type, location: CGPoint(x: x, y: 100 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
      ))
      panel.sendEvent(event)
    }
    var last: String?
    repeat { last = await said.next() } while last?.hasPrefix("end") == false
    #expect(last == "end \(CGRect(x: 50, y: 30, width: 100, height: 50))")
  }
}
