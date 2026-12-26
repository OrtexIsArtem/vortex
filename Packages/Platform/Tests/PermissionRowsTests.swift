import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore
import VortexPlatform

/// A feature's permission rows do their own work. They stand in a panel off every display that never takes the keyboard, and
/// their buttons are clicked through AppKit, as in the window.
@Suite(.timeLimit(.minutes(10)))
@MainActor
struct PermissionRowsTests {
  final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
  }

  /// Takes the first click wherever it lands, as the app's window does.
  final class Hosting<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }

  /// What the rows ask for, as it comes.
  let asked = AsyncStream.makeStream(of: String.self)

  /// A page whose feature needs Notifications, which read as `status`.
  func show(_ status: PermissionStatus) -> Panel {
    _ = NSApplication.shared
    @Shared(.permissionStatuses) var statuses
    $statuses.withLock { $0 = [.notifications: status] }
    let panel = Panel(
      contentRect: CGRect(x: -20_000, y: -20_000, width: 500, height: 100), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false
    )
    panel.contentView = withDependencies {
      $0.permissionPage.open = { [asked] permission in asked.continuation.yield("the page of \(permission)") }
      $0.permissionsClient.refresh = { [asked] in asked.continuation.yield("a new read") }
      $0.systemClient.relaunch = { [asked] in asked.continuation.yield("a relaunch") }
    } operation: {
      Hosting(rootView: VStack(spacing: 0) {
        PermissionRows([PermissionNeed(.notifications, reason: "Tells you when a timer ends.")])
        Spacer(minLength: 0)
      })
    }
    panel.orderFrontRegardless()
    return panel
  }

  /// Off, "Turn on" opens the shell's page; granted for the next launch, "Restart Vortex" relaunches. And the statuses are
  /// read again as the rows appear.
  @Test
  func eachButtonDoesWhatItSays() async {
    var asked = asked.stream.makeAsyncIterator()
    for (status, asks) in [(PermissionStatus.notGranted, "the page of notifications"), (.grantedAfterRestart, "a relaunch")] {
      let panel = show(status)
      defer { panel.orderOut(nil) }
      #expect(await asked.next() == "a new read")
      // The button at the end of the first row, which is 48 pt tall.
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let click = NSEvent.mouseEvent(
          with: type, location: CGPoint(x: 470, y: 76), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
        )
        if let click { panel.sendEvent(click) }
      }
      #expect(await asked.next() == asks)
    }
  }

  /// Given or taken back while the page shows, a permission's row goes or comes at once.
  @Test
  func theRowsFollowWhatMacOSSays() throws {
    let panel = show(.notGranted)
    defer { panel.orderOut(nil) }
    let content = try #require(panel.contentView)
    let row = content.fittingSize.height
    #expect(row > 0)
    @Shared(.permissionStatuses) var statuses
    for (status, height) in [(PermissionStatus.granted, 0), (.notGranted, row), (.notNeeded, 0), (.grantedAfterRestart, row)] {
      $statuses.withLock { $0 = [.notifications: status] }
      content.layoutSubtreeIfNeeded()
      #expect(content.fittingSize.height == height, "\(status)")
    }
  }

  /// Once all works no row shows, and nothing takes room. The statuses are read again all the same, as macOS doesn't tell
  /// when notifications are turned off.
  @Test
  func withoutARowTheyReadAgainToo() async {
    let panel = show(.granted)
    defer { panel.orderOut(nil) }
    var asked = asked.stream.makeAsyncIterator()
    #expect(await asked.next() == "a new read")
    #expect(NSHostingView(rootView: PermissionRows([PermissionNeed(.notifications, reason: "")])).fittingSize.height == 0)
  }
}
