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

  /// Its content hears that the window opens or closes as it does, not later, with the next change of what it shows: that
  /// one may be a reducer's.
  @Test
  func theContentHearsAtOnceThatTheWindowOpensAndCloses() {
    struct Listener: View {
      let hear: (Bool) -> Void
      @Environment(\.isWindowOpen) private var isWindowOpen
      var body: some View { Color.clear.onChange(of: isWindowOpen) { hear($1) } }
    }
    var (heard, isOpen) = ([Bool](), true)
    window.install(content: Listener { heard.append($0) }, menu: NSMenu()) { (isOpen, .regular) }
    defer { window.qaPanel?.close() }
    window.present(.hotkey)
    #expect(heard == [true])
    isOpen = false
    window.dismiss()
    #expect(heard == [true, false])
  }

  /// So what the settings page sends as it shows never comes in the middle of another action, which the library reports and
  /// a later version of it won't allow. On macOS 27 it did: SwiftUI starts a view's task at once there.
  @Test
  func theSettingsPageSendsNothingInTheMiddleOfAnotherAction() {
    let state = ShellFeature.State(settings: ShellSettings(), features: [.home], onboarding: .finished)
    let store = Store(initialState: state) {
      ShellFeature()
    } withDependencies: {
      $0 = ShellFeatureTests().makeStore().dependencies
      $0.launchAtLoginClient.status = { .enabled }
    }
    window.install(content: SettingsView(store: store), menu: NSMenu()) { (true, .regular) }
    defer { window.qaPanel?.close() }
    window.present(.hotkey)
    store.send(.launchAtLoginStatusLoaded(.requiresApproval))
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
