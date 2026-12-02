import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import FeatureAirAlerts

@MainActor
struct AirAlertsFeatureTests {
  @Test
  func startReadsTheBundledTreeAndMapOnce() async {
    let store = TestStore(initialState: AirAlertsFeature.State()) {
      AirAlertsFeature()
    }
    await store.send(.start)
    await store.receive(\.loaded, timeout: .seconds(30)) {
      $0.regions = Fixture.regions
      $0.map = Fixture.map
    }
    await store.send(.start)
  }

  @Test
  func choosingAHromadaKeepsItAndShowsItsStatus() async {
    var state = AirAlertsFeature.State()
    state.regions = Fixture.regions
    state.map = Fixture.map
    let store = TestStore(initialState: state) {
      AirAlertsFeature()
    }
    await store.send(.queryChanged("полтава")) {
      $0.query = "полтава"
    }
    #expect(store.state.results.map(\.id).contains("1060"))
    // Before any answer, the hromada's status is unknown, never calm.
    await store.send(.hromadaChosen("1060")) {
      $0.$settings.withLock { $0.hromada = "1060" }
      $0.query = ""
    }
    #expect(store.state.hromadaStatus == .unknown)
    #expect(store.state.areas.values.allSatisfy { $0 == .unknown })

    await store.send(.notchSwitched(true)) {
      $0.$settings.withLock { $0.showsInNotch = true }
    }
    await store.send(.notificationsSwitched(true)) {
      $0.$settings.withLock { $0.notifies = true }
    }
  }

  @Test
  func settingsReadWhatTheyCanAndDefaultTheRest() throws {
    let settings = try JSONDecoder().decode(AirAlertsSettings.self, from: Data(#"{"hromada": 1060, "showsInNotch": true}"#.utf8))
    #expect(settings.hromada == nil)
    #expect(settings.showsInNotch)
    #expect(!settings.notifies)
  }

  @Test
  func linksOpenInTheBrowser() async {
    let opened = LockIsolated<[URL]>([])
    let store = TestStore(initialState: AirAlertsFeature.State()) {
      AirAlertsFeature()
    } withDependencies: {
      $0.fileClient.open = { url in opened.withValue { $0.append(url) } }
    }
    await store.send(.linkTapped(AirAlertsFeature.sirenURL))
    #expect(opened.value == [AirAlertsFeature.sirenURL])
  }

  /// The status first, Small or Medium, then the map, Medium, Wide or Full: Home's rules hold.
  @Test
  func widgetsFollowHomesRules() {
    let widgets = AirAlertsModule.makeHomeWidgets()
    #expect(widgets.map(\.id) == ["airalerts.status", "airalerts.map"])
    #expect(widgets.map(\.place) == [.grid([.small, .medium]), .grid([.medium, .wide, .full])])
    #expect(HomeWidget.problems(widgets, feature: AirAlertsModule.id).isEmpty)
  }
}
