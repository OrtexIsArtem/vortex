import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureOutages

@MainActor
struct OutagesFeatureTests {
  @Test
  func choosingARegionTakesItsFirstOperatorAndAsksForTheQueue() async {
    let store = TestStore(initialState: OutagesFeature.State()) {
      OutagesFeature()
    }

    await store.send(.regionChosen("dnipropetrovsk")) {
      $0.$settings.withLock {
        $0.region = "dnipropetrovsk"
        $0.operatorID = "dtek-dnipro"
      }
    }
    await store.send(.operatorChosen("cek")) {
      $0.$settings.withLock { $0.operatorID = "cek" }
    }
    await store.send(.queueChosen("6.2")) {
      $0.$settings.withLock { $0.queue = "6.2" }
    }
    // Another region: its operator, and the queue is chosen again.
    await store.send(.regionChosen("poltava")) {
      $0.$settings.withLock {
        $0.region = "poltava"
        $0.operatorID = "poltavaoblenergo"
        $0.queue = nil
      }
    }
  }

  @Test
  func onlyTheOperatorsOwnQueuesAndTheRegionsOperatorsAreTaken() async {
    let store = TestStore(initialState: OutagesFeature.State()) {
      OutagesFeature()
    }
    await store.send(.regionChosen("kyiv")) {
      $0.$settings.withLock {
        $0.region = "kyiv"
        $0.operatorID = "dtek-kyiv"
      }
    }
    // Kyiv's queues have one half each since its renumbering; CEK is Dnipro's.
    await store.send(.queueChosen("5.2"))
    await store.send(.operatorChosen("cek"))
    await store.send(.regionChosen("volyn"))
  }

  /// DTEK Dnipro renumbered into 18 queues of one half: a saved 5.2 is gone, and the person picks another.
  @Test
  func aQueueTheOperatorNoLongerHasIsGone() {
    let state = OutagesFeature.State()
    state.$settings.withLock {
      $0.region = "dnipropetrovsk"
      $0.operatorID = "dtek-dnipro"
      $0.queue = "5.2"
    }
    #expect(state.goneQueue == "5.2")
    #expect(state.queue == nil)
    state.$settings.withLock { $0.queue = "5.1" }
    #expect(state.goneQueue == nil)
    #expect(state.queue == "5.1")
  }

  /// "Find your queue" and the links under the schedule open in the browser.
  @Test
  func findYourQueueOpensTheOperatorsPage() async {
    let opened = LockIsolated<[URL]>([])
    let store = TestStore(initialState: OutagesFeature.State()) {
      OutagesFeature()
    } withDependencies: {
      $0.fileClient.open = { url in opened.withValue { $0.append(url) } }
    }
    await store.send(.regionChosen("chernivtsi")) {
      $0.$settings.withLock {
        $0.region = "chernivtsi"
        $0.operatorID = "chernivtsioblenergo"
      }
    }
    let lookup = URL(string: "https://oblenergo.cv.ua/shutdowns-search/")!
    #expect(store.state.chosenOperator?.queueLookup == lookup)
    await store.send(.linkTapped(lookup))
    #expect(opened.value == [lookup])
  }

  /// The clock ticks on each minute from the start, the tab shown or not: the countdown, the half-hours and the warnings
  /// move on time.
  @Test
  func theClockTicksOnEachMinute() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    await harness.pass(seconds: 59)
    await harness.settle()
    #expect(harness.store.state.now == recorded)
    await harness.pass(seconds: 1)
    await harness.settle()
    #expect(harness.store.state.now == recorded + 60)
    await harness.store.send(.stop)
  }

  /// The warnings are off at first; turning notifications on asks for them on the shell's page, as long as macOS hasn't
  /// granted them, now or from the next launch, as the row's switch shows.
  @Test
  func turningNotificationsOnAsksForThemOnlyWhenNotGranted() async {
    let harness = Harness()
    #expect(!harness.store.state.settings.showsInNotch && !harness.store.state.settings.notifies)
    await harness.store.send(.notificationsToggled(true))
    #expect(harness.store.state.settings.notifies)
    #expect(harness.permissionPages.value == [.notifications])
    @Shared(.permissionStatuses) var statuses
    for status in [PermissionStatus.granted, .grantedAfterRestart] {
      $statuses.withLock { $0[.notifications] = status }
      await harness.store.send(.notificationsToggled(false))
      await harness.store.send(.notificationsToggled(true))
    }
    #expect(harness.permissionPages.value == [.notifications])
  }

  @Test
  func brokenSettingsKeysAreNotChosen() throws {
    let json = #"{"region": 5, "operator": "poltavaoblenergo", "showsInNotch": "yes", "warnedOutage": "soon"}"#
    let settings = try JSONDecoder().decode(OutagesSettings.self, from: Data(json.utf8))
    #expect(settings.region == nil)
    #expect(settings.operatorID == "poltavaoblenergo")
    #expect(settings.queue == nil)
    #expect(!settings.showsInNotch && !settings.notifies)
    #expect(settings.warnedOutage == nil)
  }

  /// The widget follows Home's rules: at most two widgets, each with one to three sizes, ids that start with the
  /// feature's id.
  @Test
  func widgetFollowsHomesRules() {
    let widgets = OutagesModule.makeHomeWidgets()
    #expect(widgets.map(\.id) == ["outages.now"])
    #expect(HomeWidget.problems(widgets, feature: OutagesModule.id).isEmpty)
  }
}
