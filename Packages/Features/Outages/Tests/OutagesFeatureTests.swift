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
    let json = #"{"region": 5, "operator": "poltavaoblenergo", "showsPossibleOutages": "no", "showsInNotch": "yes", "warnedOutage": "soon"}"#
    let settings = try JSONDecoder().decode(OutagesSettings.self, from: Data(json.utf8))
    #expect(settings.region == nil)
    #expect(settings.operatorID == "poltavaoblenergo")
    #expect(settings.queue == nil)
    #expect(settings.showsPossibleOutages)
    #expect(!settings.showsInNotch && !settings.notifies)
    #expect(settings.warnedOutage == nil)
  }

  /// Possible outages show at first, in a file saved before the switch came too; turned off, they stay off.
  @Test
  func possibleOutagesShowAtFirstAndTheSwitchSavesTheChoice() async throws {
    #expect(OutagesSettings().showsPossibleOutages)
    let older = #"{"region": "poltava", "operator": "poltavaoblenergo", "queue": "5.1", "showsInNotch": true}"#
    #expect(try JSONDecoder().decode(OutagesSettings.self, from: Data(older.utf8)).showsPossibleOutages)

    let store = TestStore(initialState: OutagesFeature.State()) {
      OutagesFeature()
    }
    await store.send(.possibleOutagesToggled(false)) {
      $0.$settings.withLock { $0.showsPossibleOutages = false }
    }
    let saved = try JSONEncoder().encode(store.state.settings)
    #expect(try !JSONDecoder().decode(OutagesSettings.self, from: saved).showsPossibleOutages)
  }

  /// The widget's header counts down to the next change, on or off, only while there's one to count to; otherwise it
  /// names the feature, or says it couldn't update, as before.
  @Test
  func widgetsHeaderCountsDownOnlyToAKnownChange() throws {
    let today = KyivDay(recorded)
    // Poltava's 5.1 at 12:20: off till 15:30, the yellow after it.
    let published = [ScheduleDay(today, .published, slots: [SlotState](pattern: "............XXXXX~......XXXXXXX~....XXXXXX~....."))]
    #expect(try state(days: published).headerChange?.period.state == .on)
    #expect(try state(days: published).headerChange?.period.start == today.start + 31 * Kyiv.halfHour)

    // Updating, and a round that failed with no schedule.
    var noSchedule = try state(days: nil)
    #expect(noSchedule.headerChange == nil)
    noSchedule.lastRound = .failed
    #expect(noSchedule.headerChange == nil)
    // A schedule no round has confirmed for an hour: the header says it couldn't update.
    var stale = try state(days: published)
    stale.lastRound = .failed
    stale.now = recorded + OutagesFeature.staleAge + 60
    #expect(stale.keepsStaleSchedule && stale.headerChange == nil)
    // No known next change: on to the schedule's end, or emergency outages, unknown all day.
    #expect(try state(days: [ScheduleDay(today, .noOutages)]).headerChange == nil)
    #expect(try state(days: [ScheduleDay(today, .emergency)]).headerChange == nil)
    // No queue, one the operator doesn't have, and one no source has any more.
    #expect(try state(queue: nil, days: nil).headerChange == nil)
    #expect(try state(queue: "7.1", days: published).headerChange == nil)
    var gone = try state(days: published)
    gone.lastRound = .queueGone
    #expect(gone.headerChange == nil)
  }

  /// The snail's middle counts down as the header does; with no change known ahead it says whether the power is on, and
  /// otherwise why there's nothing to count on.
  @Test
  func spiralsCentreSaysWhatItCan() throws {
    let today = KyivDay(recorded)
    let published = [ScheduleDay(today, .published, slots: [SlotState](pattern: "............XXXXX~......XXXXXXX~....XXXXXX~....."))]
    let counting = try state(days: published)
    #expect(counting.spiralCentre == .countdown(try #require(counting.headerChange)))
    // On, or off, to the schedule's end.
    #expect(try state(days: [ScheduleDay(today, .noOutages)]).spiralCentre == .state(.on))
    let offToTheEnd = [SlotState](pattern: String(repeating: ".", count: 24) + String(repeating: "X", count: 24))
    #expect(try state(days: [ScheduleDay(today, .published, slots: offToTheEnd)]).spiralCentre == .state(.off))
    // None for today: not out yet, or emergency outages instead.
    #expect(try state(days: [ScheduleDay(today, .waiting)]).spiralCentre == .noSchedule)
    #expect(try state(days: [ScheduleDay(today, .emergency)]).spiralCentre == .noSchedule)
    // Updating, a round that failed with no schedule, and a schedule kept stale.
    var noSchedule = try state(days: nil)
    #expect(noSchedule.spiralCentre == .updating)
    noSchedule.lastRound = .failed
    #expect(noSchedule.spiralCentre == .couldNotUpdate)
    var stale = try state(days: published)
    stale.lastRound = .failed
    stale.now = recorded + OutagesFeature.staleAge + 60
    #expect(stale.spiralCentre == .couldNotUpdate)
  }

  /// Beside the snail, today's hours on, off and possibly off: the yellow counts as on while possible outages are
  /// hidden, unknown half-hours aren't counted, and without today's schedule there are none.
  @Test
  func todaysHoursByState() throws {
    let today = KyivDay(recorded)
    // POE's 5.1 on 3 December, its last half-hour unknown.
    let slots = [SlotState](pattern: "XX~...........XXXXX~......XXXXXXX~....XXXXXX~..?")
    let poltava = try state(days: [ScheduleDay(today, .published, slots: slots)])
    #expect(poltava.todayHours == [.on: 11.5, .off: 10, .maybe: 2])
    poltava.$settings.withLock { $0.showsPossibleOutages = false }
    #expect(poltava.todayHours == [.on: 13.5, .off: 10])
    #expect(try state(days: [ScheduleDay(today, .noOutages)]).todayHours == [.on: 24])
    #expect(try state(days: [ScheduleDay(today, .waiting)]).todayHours == nil)
    #expect(try state(days: nil).todayHours == nil)
  }

  /// Poltava's `queue`, at 12:20 on 2 December, with a schedule of `days`, on settings of its own.
  func state(queue: String? = "5.1", days: [ScheduleDay]?) throws -> OutagesFeature.State {
    var settings = OutagesSettings()
    settings.region = "poltava"
    settings.operatorID = "poltavaoblenergo"
    settings.queue = queue
    var state = OutagesFeature.State()
    state.$settings = Shared(value: settings)
    state.now = recorded
    state.schedule = try days.map { try OutageSchedule(Reading(days: $0), queue: queue ?? "5.1", source: .poe, fetched: recorded) }
    return state
  }

  /// The widgets, "Now" and "Spiral", follow Home's rules: at most two widgets, each with one to three sizes, ids that
  /// start with the feature's id.
  @Test
  func widgetFollowsHomesRules() {
    let widgets = OutagesModule.makeHomeWidgets()
    #expect(widgets.map(\.id) == ["outages.now", "outages.spiral"])
    #expect(HomeWidget.problems(widgets, feature: OutagesModule.id).isEmpty)
  }
}
