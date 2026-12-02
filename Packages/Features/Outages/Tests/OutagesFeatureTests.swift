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
    await store.send(.queueLookupTapped)
    #expect(opened.value == [URL(string: "https://oblenergo.cv.ua/shutdowns-search/")!])
  }

  @Test
  func brokenSettingsKeysAreNotChosen() throws {
    let settings = try JSONDecoder().decode(OutagesSettings.self, from: Data(#"{"region": 5, "operator": "poltavaoblenergo"}"#.utf8))
    #expect(settings.region == nil)
    #expect(settings.operatorID == "poltavaoblenergo")
    #expect(settings.queue == nil)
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
