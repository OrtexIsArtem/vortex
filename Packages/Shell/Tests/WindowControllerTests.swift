import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// The window itself, off the displays as in a QA run, under the shell's real reducer. Effects bring it the shell's orders,
/// and nothing keeps two effects in order: here they land in the order they were given, or the other way round.
@MainActor
struct WindowControllerTests {
  private let window = WindowController(isQA: true)
  private let orders = LockIsolated<[@MainActor @Sendable () -> Void]>([])

  @Test(arguments: [false, true])
  func openedAndClosedAtOnceItIsClosed(newestFirst: Bool) async {
    let store = makeStore()
    defer { window.qaPanel?.close() }
    await send(.openHotkeyPressed, .openHotkeyPressed, to: store, newestFirst: newestFirst)
    #expect(!store.state.isOpen && window.qaPanel?.isVisible == false)
  }

  @Test(arguments: [false, true])
  func closedAndOpenedAtOnceItIsOpen(newestFirst: Bool) async {
    let store = makeStore()
    defer { window.qaPanel?.close() }
    await send(.openHotkeyPressed, to: store)
    #expect(window.qaPanel?.isVisible == true)
    await send(.openHotkeyPressed, .openHotkeyPressed, to: store, newestFirst: newestFirst)
    #expect(store.state.isOpen && window.qaPanel?.isVisible == true)
  }

  /// "More widgets in Features" in Home's editor: the tab gives the large window back, then the catalog takes it.
  @Test(arguments: [false, true])
  func theCatalogHasItsLargeWindowAfterATabThatHadOne(newestFirst: Bool) async {
    let store = makeStore()
    defer { window.qaPanel?.close() }
    await send(.openHotkeyPressed, to: store)
    #expect(window.qaContentSize == WindowSize.regular.size)
    await send(.windowRequested("timer", WindowRequest(size: .large, isFocused: true)), to: store)
    #expect(window.qaContentSize == WindowSize.large.size)
    await send(.windowRequested("timer", .regular), .tabSelected(.catalog), to: store, newestFirst: newestFirst)
    #expect(store.state.windowSize == .large && window.qaContentSize == WindowSize.large.size)
  }

  private func makeStore() -> TestStoreOf<ShellFeature> {
    let store = ShellFeatureTests().makeStore()
    store.exhaustivity = .off
    store.dependencies.continuousClock = ImmediateClock()
    store.dependencies.windowClient.present = { [window, orders] reason in
      orders.withValue { $0.append { window.present(reason) } }
    }
    store.dependencies.windowClient.dismiss = { [window, orders] in orders.withValue { $0.append { window.dismiss() } } }
    store.dependencies.windowClient.setSize = { [window, orders] size in
      orders.withValue { $0.append { window.setSize(size) } }
    }
    window.install(content: Color.clear, menu: NSMenu()) { (store.state.isOpen, store.state.windowSize) }
    return store
  }

  /// All that these order lands only once the last of them is sent.
  private func send(
    _ actions: ShellFeature.Action..., to store: TestStoreOf<ShellFeature>, newestFirst: Bool = false
  ) async {
    for action in actions { await store.send(action).finish() }
    let landing = orders.withValue { orders in
      defer { orders = [] }
      return newestFirst ? orders.reversed() : orders
    }
    for order in landing { order() }
  }
}
