import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureSecrets

/// Claude's requests in the Keys tab, clicked through AppKit as in the window: in a panel off every display that never takes
/// the keyboard.
@MainActor
struct KeysTabTests {
  final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
  }

  /// Takes the first click wherever it lands, as the app's window does.
  final class Hosting<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }

  let store: StoreOf<SecretsFeature>

  init() {
    var state = SecretsFeature.State()
    state.isEnabled = true
    state.keys = [
      SecretKey(id: UUID(0), name: "prod-db", kind: KeyKind(value: "x"), note: "", createdAt: .distantPast, expiresAt: nil, lastUsedAt: nil),
    ]
    store = Store(initialState: state) { SecretsFeature() } withDependencies: {
      $0.continuousClock = TestClock()
      $0.date = .constant(Date(timeIntervalSinceReferenceDate: 800_000_000))
      $0.uuid = .incrementing
      $0.database = VortexDatabase.inMemory()
      $0.keychainClient.read = { _, _ in "value" }
      $0.commandClient.run = { _, _, _, _ in .init(exitCode: 0) }
      $0.mcpServer.reply = { _, _ in }
    }
  }

  func showTheTab() -> Panel {
    _ = NSApplication.shared
    let size = CGSize(width: 620, height: 440)
    let panel = Panel(
      contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false
    )
    panel.contentView = Hosting(rootView: SecretsView(store: store).environment(\.isWindowOpen, true).frame(width: size.width, height: size.height))
    panel.orderFrontRegardless()
    return panel
  }

  /// A session of its own asks for the key.
  func ask(_ number: Int) {
    let session = MCPSession(id: "s\(number)", client: "Claude Code"), command: JSONValue = ["command": "psql \"{{prod-db}}\""]
    store.send(.server(.sessionStarted(session)))
    store.send(.server(.call(MCPCall(id: UUID(number), session: session.id, client: session.client, tool: .run, arguments: command))))
  }

  /// From now on clicks where Allow of the first request stands, until a request hears one: how long that took.
  func timeUntilAClickIsHeard(in panel: Panel) async throws -> Duration {
    let start = ContinuousClock.now, asked = store.approvals.count
    // On GitHub's slow machines the tab may wait minutes for the main thread, which it shares with other tests.
    let patience = Duration.seconds(ProcessInfo.processInfo.environment["CI"] == nil ? 10 : 300)
    while ContinuousClock.now - start < patience {
      for y in stride(from: 140, to: 180, by: 8) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          let event = NSEvent.mouseEvent(
            with: type, location: CGPoint(x: panel.frame.width - 56, y: panel.frame.height - CGFloat(y)), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
            clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
          )
          if let event { panel.sendEvent(event) }
        }
        if store.approvals.count < asked { return ContinuousClock.now - start }
      }
      try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("no request heard a click")
    return .zero
  }

  /// As a request goes, the next one slides under the pointer: a click meant for the first would allow it unread.
  @Test
  func asTheRequestsChangeTheyTakeNoClickForHalfASecond() async throws {
    for number in 1...3 { ask(number) }
    let panel = showTheTab()
    defer { panel.close() }
    _ = try await timeUntilAClickIsHeard(in: panel)
    #expect(store.approvals.map(\.call.session) == ["s2", "s3"])
    #expect(try await timeUntilAClickIsHeard(in: panel) >= .milliseconds(500))
    // One more comes and goes again: the list is as it was, and its half second starts anew.
    try await Task.sleep(for: .milliseconds(700))
    ask(4)
    try await Task.sleep(for: .milliseconds(300))
    store.send(.server(.cancelled(UUID(4))))
    #expect(store.approvals.map(\.call.session) == ["s3"])
    #expect(try await timeUntilAClickIsHeard(in: panel) >= .milliseconds(500))
  }

  /// Whatever the folder is called, the tab cuts none of it off, as the card at the notch doesn't.
  @Test
  func theTabShowsTheWholeFolder() {
    func height(_ folder: String) -> CGFloat {
      let call = MCPCall(id: UUID(1), session: "s1", client: "Claude Code", tool: .run, arguments: ["cwd": .string(folder)])
      let approval = Approval(id: UUID(1), call: call, names: ["prod-db"], command: "psql \"{{prod-db}}\"")
      return NSHostingView(rootView: ApprovalCard(approval: approval, commandHeight: 150, deny: {}, allow: {}).frame(width: 560)).fittingSize.height
    }
    #expect(height("/shop\nsecond line") > height("/shop") && height(String(repeating: "/deep", count: 40)) > height("/shop"))
  }
}
