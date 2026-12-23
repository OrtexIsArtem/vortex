import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

extension Country {
  /// As Air Alerts and Power Outages declare it.
  static let ukraine = Country(
    code: "UA", timeZones: ["Europe/Kyiv", "Europe/Kiev", "Europe/Uzhgorod", "Europe/Zaporozhye"], label: "For Ukraine"
  )
}

extension FeatureDescriptor {
  /// Features that go online, as Air Alerts and Power Outages declare it: made for one country, neither recommended.
  static let alerts = FeatureDescriptor(
    id: "airalerts",
    title: "Air Alerts",
    symbol: "exclamationmark.triangle",
    internetAccess: InternetAccess(
      hosts: [
        InternetAccess.Host(name: "siren.pp.ua"),
        InternetAccess.Host(name: "api.alerts.in.ua", note: "only if you add your alerts.in.ua token"),
      ],
      reason: "Checks for alerts every 10 seconds."
    ),
    isBeta: true,
    country: .ukraine
  )
  static let outages = FeatureDescriptor(
    id: "outages",
    title: "Power Outages",
    symbol: "bolt.slash",
    internetAccess: InternetAccess(
      hosts: [InternetAccess.Host(name: "app.yasno.ua"), InternetAccess.Host(name: "raw.githubusercontent.com")],
      reason: "Checks your region's schedule every 15 minutes."
    ),
    isBeta: true,
    country: .ukraine
  )
}

/// The shell lets a feature that goes online reach its hosts only while it runs: allowed right before it starts, taken
/// back right after it stops, and never for one the user hasn't added.
@MainActor
struct InternetAccessTests {
  let shell = ShellFeatureTests()
  /// The gate's calls and the features' starts and stops, in the order they came.
  let calls = LockIsolated<[String]>([])

  func makeStore(_ configure: (inout ShellSettings) -> Void) -> TestStoreOf<ShellFeature> {
    let store = shell.makeStore(features: [.home, .timer, .alerts, .outages], configure)
    store.dependencies.featuresClient.setEnabled = { [calls] id, isEnabled in
      calls.withValue { $0.append("\(id):\(isEnabled)") }
    }
    store.dependencies.internetGate.allow = { [calls] id, hosts in
      calls.withValue { $0.append("allow \(id): \(hosts.map { $0.sorted().joined(separator: " ") } ?? "nil")") }
    }
    return store
  }

  /// A fresh install, its features chosen: the features that go online weren't added, so the launch allows no host and
  /// starts neither, while the others start as always.
  @Test
  func launchWithNoOnlineFeatureAddedAllowsNoHostAndStartsNothing() async {
    let store = makeStore { settings in
      settings.settleAddedFeatures(all: [.home, .timer, .alerts, .outages], isFreshInstall: true)
      settings.featuresChosen = true
    }
    #expect(store.state.settings.addedFeatures == ["home", "timer"])
    await shell.launch(store)
    await store.finish()
    #expect(calls.value == ["home:true", "timer:true"])
  }

  /// One the user added gets its hosts at launch, right before it starts.
  @Test
  func launchAllowsAnAddedFeaturesHostsBeforeItStarts() async {
    let store = makeStore { $0.addedFeatures = ["home", "airalerts"] }
    await shell.launch(store)
    await store.finish()
    #expect(calls.value == ["home:true", "allow airalerts: api.alerts.in.ua siren.pp.ua", "airalerts:true"])
  }

  /// The launch starts what runs once its erases are done, which may wait, as on the keychain's prompt: a feature removed
  /// meanwhile never starts, so it never gets its hosts back after their revoke.
  @Test
  func aFeatureRemovedWhileTheLaunchErasesNeverStarts() async {
    let (erase, finishErase) = AsyncStream.makeStream(of: Void.self)
    let store = makeStore {
      $0.addedFeatures = ["home", "outages"]
      $0.pendingErase = ["airalerts"]
    }
    store.dependencies.featuresClient.eraseData = { _ in for await _ in erase { return } }
    let names = shell.prepareLaunch(store)
    await store.send(.task) {
      $0.settings.pendingErase = []
      $0.isErasing = true
    }
    await store.receive(\.cards.task)
    await store.send(.featureRemoved("outages")) {
      $0.settings.addedFeatures = ["home"]
      $0.removedForUndo = "outages"
    }
    finishErase.yield()
    await store.receive(\.erased) { $0.isErasing = false }
    await store.receive(\.launchAtLoginStatusLoaded)
    await store.receive(\.onboarding.systemSettingsNamesLoaded) { $0.onboarding.settingsNames = names }
    await store.receive(\.started) { $0.isStarted = true }
    await store.receive(\.homeWidgetsLoaded) { $0.homeWidgets = [] }
    await shell.clock.advance(by: .seconds(5))
    await store.receive(\.undoExpired) { $0.removedForUndo = nil }
    await store.finish()
    #expect(calls.value == ["home:true"])
  }

  @Test
  func addingAllowsHostsBeforeStartAndRemovingRevokesAfterStop() async {
    let store = makeStore { $0.addedFeatures = ["home", "timer"] }
    await store.send(.featureAdded("airalerts")) {
      $0.settings.addedFeatures = ["home", "timer", "airalerts"]
      $0.settings.lastTab = "feature:airalerts"
    }
    await shell.clock.advance(by: .milliseconds(400))
    await store.finish()
    #expect(calls.value == ["allow airalerts: api.alerts.in.ua siren.pp.ua", "airalerts:true"])
    await store.send(.featureRemoved("airalerts")) {
      $0.settings.addedFeatures = ["home", "timer"]
      $0.removedForUndo = "airalerts"
    }
    await shell.clock.advance(by: .seconds(5))
    await store.receive(\.undoExpired) { $0.removedForUndo = nil }
    await store.finish()
    #expect(calls.value.suffix(2) == ["airalerts:false", "allow airalerts: nil"])
  }

  /// On a Mac in no country it is made for, the onboarding's Features page never offers a feature that goes online, and
  /// its check adds none: the user adds it from its catalog page, which shows the hosts it reaches. On a Mac in its
  /// country: OnboardingCountryTests.
  @Test
  func theOnboardingNeverOffersAFeatureThatGoesOnline() async {
    var settings = ShellSettings()
    settings.settleAddedFeatures(all: [.home, .timer, .alerts], isFreshInstall: true)
    let state = ShellFeature.State(settings: settings, features: [.home, .timer, .alerts], onboarding: .at(.features))
    let store = TestStore(initialState: state) { ShellFeature() }
    store.timeout = .seconds(60)
    #expect(store.state.onboarding.choosable.map(\.id) == ["timer"])
    await store.send(.onboarding(.featureToggled("airalerts")))
    #expect(store.state.settings.addedFeatures == ["home", "timer"])
  }

  /// Its page in Settings › Features reads when it last went online, as the page shows.
  @Test
  func itsSettingsPageShowsWhenItLastWentOnline() async {
    let store = makeStore { $0.addedFeatures = ["home", "airalerts"] }
    let date = Date(timeIntervalSince1970: 1_000)
    store.dependencies.internetGate.lastRequest = { id in id == "airalerts" ? date : nil }
    await store.send(.featureSettingsShown("airalerts"))
    await store.receive(\.lastRequestLoaded) { $0.lastRequests["airalerts"] = date }
  }
}
