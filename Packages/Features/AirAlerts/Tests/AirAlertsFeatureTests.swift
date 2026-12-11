import ComposableArchitecture
import Foundation
import SwiftUI
import Testing
import VortexCore

@testable import FeatureAirAlerts
@_spi(Internals) import Sharing

@MainActor
struct AirAlertsFeatureTests {
  @Test
  func startReadsTheTreeAndMapOnce() async {
    let harness = Harness()
    let store = harness.makeStore {
      $0.regions = nil
      $0.map = nil
    }
    await store.send(.start)
    await store.receive(\.loaded, timeout: .seconds(30))
    #expect(store.state.regions == Fixture.regions)
    #expect(store.state.map == Fixture.map)
    await store.send(.stop)
    // A second run keeps them.
    await store.send(.start)
    #expect(store.state.regions == Fixture.regions)
    await store.send(.stop)
  }

  @Test
  func choosingAnAreaKeepsItAndShowsItsStatus() async {
    let harness = Harness()
    let store = harness.makeStore { $0.$settings.withLock { $0.area = nil } }
    await store.send(.queryChanged("полтава"))
    #expect(store.state.results.map(\.id).contains("1060"))
    // Before any answer, the area's status is unknown, never calm.
    await store.send(.areaChosen("1060"))
    #expect(store.state.settings.area == "1060")
    #expect(store.state.areaStatus == .unknown)
    #expect(store.state.areas.values.allSatisfy { $0 == .unknown })
  }

  /// The picker's search starts empty each time it opens, in the tab or the settings: what was typed goes as the picker
  /// closes, whether a place was picked or not.
  @Test
  func thePickersSearchStartsEmptyEachTimeItOpens() async {
    let store = Harness().makeStore()
    await store.send(.queryChanged("полтава"))
    await store.send(.pickerClosed)
    #expect(store.state.query == "")
    #expect(store.state.results == Fixture.regions.places)
  }

  /// The maps outline the oblast over the person's area, and none before one is chosen.
  @Test
  func theOwnOblastFollowsTheArea() async {
    let harness = Harness()
    let store = harness.makeStore { $0.$settings.withLock { $0.area = nil } }
    #expect(store.state.ownOblast.isEmpty)
    await store.send(.areaChosen("1060"))
    #expect(store.state.ownOblast == ["UA5302", "UA5304", "UA5306", "UA5308"])
  }

  /// The area is kept under `area`, whatever its kind: a hromada loads as it was saved, and an oblast chosen now, as
  /// «Київ» finds it, is kept the same way and outlined itself.
  @Test
  func anAreaIsKeptUnderItsKeyWhateverItsKind() async throws {
    let saved = try JSONDecoder().decode(AirAlertsSettings.self, from: Data(#"{"area": "1060", "showsInNotch": true}"#.utf8))
    #expect(saved.area == "1060")
    let store = Harness().makeStore { $0.$settings.withLock { $0 = saved } }
    #expect(store.state.area?.kind == .hromada && store.state.areaStatus == .unknown)
    #expect(store.state.ownOblast == ["UA5302", "UA5304", "UA5306", "UA5308"])

    await store.send(.queryChanged("Київ"))
    #expect(store.state.results.map(\.id) == ["14", "31"])
    await store.send(.areaChosen("14"))
    #expect(store.state.area?.kind == .oblast)
    #expect(store.state.ownOblast == Set(Fixture.map.shapes.map(\.id).filter { $0.hasPrefix("UA32") }))
    let kept = try JSONDecoder().decode(AirAlertsSettings.self, from: JSONEncoder().encode(store.state.settings))
    #expect(kept.area == "14" && kept.showsInNotch)
  }

  /// A key that can't be read falls back to its default. A key the feature no longer reads is left alone: the area's
  /// before 4 December 2026, `hromada`, so it is chosen again.
  @Test
  func settingsReadWhatTheyCanAndDefaultTheRest() throws {
    let settings = try JSONDecoder().decode(AirAlertsSettings.self, from: Data(#"{"area": 1060, "showsInNotch": true}"#.utf8))
    #expect(settings.area == nil)
    #expect(settings.showsInNotch)
    #expect(!settings.notifies)
    let older = Data(#"{"hromada": "1060", "notifies": true}"#.utf8)
    let loaded = try JSONDecoder().decode(AirAlertsSettings.self, from: older)
    #expect(loaded.area == nil && loaded.notifies && !loaded.showsInNotch)
  }

  /// City names show on a fresh install and with a settings file from before their switch; turned off, they stay off.
  @Test
  func cityNamesShowUntilTurnedOff() throws {
    #expect(AirAlertsSettings().showsCityNames)
    let older = try JSONDecoder().decode(AirAlertsSettings.self, from: Data(#"{"area": "1060", "notifies": true}"#.utf8))
    #expect(older.showsCityNames)
    #expect(older.area == "1060" && older.notifies)
    var hidden = AirAlertsSettings()
    hidden.showsCityNames = false
    #expect(try JSONDecoder().decode(AirAlertsSettings.self, from: JSONEncoder().encode(hidden)) == hidden)
  }

  /// The city names' switch turns them off and on again, and the settings file keeps each.
  @Test
  func theCityNamesSwitchFlipsTheSettingAndSavesIt() async {
    let files = LockIsolated<[URL: Data]>([:])
    /// What the settings file holds.
    func saved() -> AirAlertsSettings? {
      files.value.first { $0.key.lastPathComponent == "airalerts.json" }
        .flatMap { try? JSONDecoder().decode(AirAlertsSettings.self, from: $0.value) }
    }
    await withDependencies {
      $0.defaultFileStorage = .inMemory(fileSystem: files)
    } operation: {
      let store = Harness().makeStore()
      #expect(store.state.settings.showsCityNames)
      await store.send(.cityNamesToggled(false))
      #expect(!store.state.settings.showsCityNames)
      #expect(saved()?.showsCityNames == false)
      await store.send(.cityNamesToggled(true))
      #expect(store.state.settings.showsCityNames)
      #expect(saved()?.showsCityNames == true)
    }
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

  /// The catalog shows a beta for Ukraine that the user adds: never recommended, its one host listed. Erase Data takes
  /// its settings and folder, and nothing else.
  @Test
  func theCatalogDescribesABetaForUkraine() {
    let descriptor = AirAlertsModule.descriptor
    #expect(descriptor.isBeta && !descriptor.isRecommended && !descriptor.isBuiltIn)
    #expect(descriptor.country?.code == "UA")
    #expect(descriptor.dataFolder == "AirAlerts")
    #expect(descriptor.keeps != nil && descriptor.eraseNote == nil)
    #expect(descriptor.internetAccess?.hosts.map(\.name) == ["siren.pp.ua"])
    #expect(descriptor.preview?.video != nil && descriptor.preview?.still != nil)
  }

  /// The status first, Small or Medium, then the map, Medium, Wide or Full: Home's rules hold.
  @Test
  func widgetsFollowHomesRules() {
    let widgets = AirAlertsModule.makeHomeWidgets()
    #expect(widgets.map(\.id) == ["airalerts.status", "airalerts.map"])
    #expect(widgets.map(\.place) == [.grid([.small, .medium]), .grid([.medium, .wide, .full])])
    #expect(HomeWidget.problems(widgets, feature: AirAlertsModule.id).isEmpty)
  }

  /// A click on either widget on Home opens the tab: neither has a control of its own.
  @Test
  func aClickOnEitherWidgetOpensTheTab() {
    #expect(AirAlertsModule.makeHomeWidgets().map(\.opensTab) == [true, true])
  }

  /// Home's editor shows each widget's sample, Kyiv under a red alert on a map of a heavy day, at each of its sizes:
  /// drawn from the sample's own alerts on the map the feature has read, it calls no client, as every client fails this
  /// test when it is called, sends the feature nothing, and never reads the area or the alerts.
  @Test
  func theWidgetsSamplesDrawFromTheirOwnAlerts() {
    var state = AirAlertsFeature.State()
    state.map = Fixture.map
    let widgets = AirAlertsModule.homeWidgets(Store(initialState: state) { AirAlertsFeature() })
    #expect(widgets.flatMap { $0.sampleProblems() }.isEmpty)
  }

  /// The map's sample draws the map, not only the header: there is more of it with the map read than without.
  @Test
  func theMapsSampleDrawsTheMap() throws {
    func drawn(_ map: UkraineMap?) throws -> Int {
      var state = AirAlertsFeature.State()
      state.map = map
      let sample = try #require(AirAlertsModule.homeWidgets(Store(initialState: state) { AirAlertsFeature() })[1].sample)
      let renderer = ImageRenderer(content: sample.environment(\.homeWidgetSize, .medium).frame(width: 266, height: 154))
      let image = try #require(renderer.cgImage)
      let data = try #require(image.dataProvider?.data)
      let bytes = try #require(CFDataGetBytePtr(data))
      return (0..<CFDataGetLength(data)).count { bytes[$0] != 0 }
    }
    #expect(try drawn(Fixture.map) > 10 * drawn(nil))
  }
}
