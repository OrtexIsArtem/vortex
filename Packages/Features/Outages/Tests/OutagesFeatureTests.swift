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
    } withDependencies: {
      // No saved answers: a new region's removal finds no Retry-After to keep.
      $0.date = .constant(recorded)
      $0.fileClient.read = { _ in throw CocoaError(.fileReadNoSuchFile) }
      $0.fileClient.remove = { _ in }
    }
    // As Harness's: a limit that only stops a hang. A region change removes the saved answers of every source it no
    // longer asks, which outlasted TestStore's 1 s on CI, where every suite runs at once on a virtual Mac's 3 cores.
    store.timeout = .seconds(60)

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
    await store.finish()
  }

  @Test
  func onlyTheOperatorsOwnQueuesAndTheRegionsOperatorsAreTaken() async {
    let store = TestStore(initialState: OutagesFeature.State()) {
      OutagesFeature()
    } withDependencies: {
      // No saved answers: a new region's removal finds no Retry-After to keep.
      $0.date = .constant(recorded)
      $0.fileClient.read = { _ in throw CocoaError(.fileReadNoSuchFile) }
      $0.fileClient.remove = { _ in }
    }
    // As Harness's: a limit that only stops a hang. A region change removes the saved answers of every source it no
    // longer asks, which outlasted TestStore's 1 s on CI, where every suite runs at once on a virtual Mac's 3 cores.
    store.timeout = .seconds(60)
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
    await store.finish()
  }

  /// A new region or operator removes the saved answers of every source it doesn't ask, which no round would read or
  /// replace again; its own sources' answers stay.
  @Test
  func aNewRegionOrOperatorRemovesTheSavedAnswersOfTheSourcesItDoesNotAsk() async {
    let harness = Harness()
    // An answer of every source, as rounds in every region would have saved.
    let every = savedFiles(Region.all.flatMap(\.operators).flatMap(\.sources))

    harness.files.setValue(Dictionary(uniqueKeysWithValues: every.map { ($0, Data()) }))
    // From Poltava to Dnipropetrovsk Oblast, which takes DTEK Dnipro, its first operator.
    await harness.store.send(.regionChosen("dnipropetrovsk")).finish()
    #expect(Set(harness.files.value.keys) == savedFiles([.yasno(region: 3, dso: 301), .outageDataUA(file: "dnipro")]))

    harness.files.setValue(Dictionary(uniqueKeysWithValues: every.map { ($0, Data()) }))
    await harness.store.send(.operatorChosen("cek")).finish()
    #expect(Set(harness.files.value.keys) == savedFiles([.yasno(region: 3, dso: 303), .svitlobot(region: "dnipro_cek")]))
  }

  /// The removal wins over the round the new region cancels, which goes on to its end: what that round saves after the
  /// removal goes too, POE's table read once the cancelled request for its regimes fails, or a save already under way.
  /// The cases run one after the other, as they share the settings.
  @Test(.serialized, arguments: [false, true])
  func aRoundANewRegionCancelsLeavesNoAnswersBehind(savingAlready: Bool) async throws {
    let harness = Harness()
    try harness.answerPOE()
    // The round waits for the new region's removal of POE's answers, even once cancelled, and goes on after it.
    let removal = AsyncStream.makeStream(of: Void.self)
    let waited = LockIsolated(false)
    let afterRemoval: @Sendable () async -> Void = {
      await Task { for await _ in removal.stream { return } }.value
      waited.setValue(true)
    }
    harness.store.dependencies.fileClient.remove = { [files = harness.files] url in
      files.withValue { $0[url] = nil }
      if url == Source.poe.savedFile { removal.continuation.yield() }
    }
    if savingAlready {
      harness.store.dependencies.fileClient.write = { [files = harness.files] data, url in
        await afterRemoval()
        files.withValue { $0[url] = data }
      }
    } else {
      let get = harness.store.dependencies.internetClient.get
      harness.store.dependencies.internetClient.get = { feature, request in
        guard request.url.lastPathComponent == "dynamic-unloading-info.php" else { return try await get(feature, request) }
        await afterRemoval()
        throw URLError(.cancelled)
      }
    }
    await harness.store.send(.start)
    await harness.store.receive(\.lastGoodLoaded)
    await harness.store.send(.regionChosen("kyiv"))
    // Every effect over, the round's too.
    await harness.store.send(.stop)
    await harness.store.finish()
    // The round went on after the removal, and left nothing.
    #expect(waited.value)
    #expect(harness.files.value.isEmpty)
  }

  /// Where the sources' answers are saved.
  private func savedFiles(_ sources: [Source]) -> Set<URL> {
    Set(sources.map(\.savedFile))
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
      // No saved answers: a new region's removal finds no Retry-After to keep.
      $0.date = .constant(recorded)
      $0.fileClient.read = { _ in throw CocoaError(.fileReadNoSuchFile) }
      $0.fileClient.remove = { _ in }
    }
    // As Harness's: a limit that only stops a hang. A region change removes the saved answers of every source it no
    // longer asks, which outlasted TestStore's 1 s on CI, where every suite runs at once on a virtual Mac's 3 cores.
    store.timeout = .seconds(60)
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
    await store.finish()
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

  /// Without a queue the widgets say what to choose in the tab: the region and the queue while there's no region, whose
  /// operator numbers the queues, the queue alone once there is one, and another queue for one its operator no longer
  /// has; once a queue is chosen, they ask nothing.
  @Test
  func theWidgetsSayWhatToChooseFirst() {
    var state = OutagesFeature.State()
    #expect(state.prompt == .regionAndQueue)
    state.$settings.withLock {
      $0.region = "dnipropetrovsk"
      $0.operatorID = "dtek-dnipro"
    }
    #expect(state.prompt == .queue)
    state.$settings.withLock { $0.queue = "5.2" }
    #expect(state.prompt == .anotherQueue("5.2"))
    state.$settings.withLock { $0.queue = "5.1" }
    #expect(state.prompt == nil)
    // No source has it any more.
    state.lastRound = .queueGone
    #expect(state.prompt == .anotherQueue("5.1"))
  }

  /// Home's editor shows each widget's sample, Kyiv's queue 3.1 at 12:20 on a day of three outages, at each of its
  /// sizes: drawn from the sample's own schedule, it calls no client, as every client fails this test when it is called.
  @Test
  func theWidgetsSamplesDrawFromTheirOwnSchedule() {
    #expect(OutagesModule.makeHomeWidgets().flatMap { $0.sampleProblems() }.isEmpty)
  }

  /// The sample's region, queue and schedule are its own, whatever the person chose: it counts down to its next outage.
  @Test
  func theSampleHasSettingsOfItsOwn() {
    let person = OutagesFeature.State()
    person.$settings.withLock {
      $0.region = "poltava"
      $0.operatorID = "poltavaoblenergo"
      $0.queue = "5.1"
    }
    let sample = OutagesFeature.State.sample
    #expect(sample.region?.id == "kyiv" && sample.queue == "3.1" && sample.prompt == nil)
    #expect(sample.headerChange?.period.state == .off)
    #expect(person.settings.region == "poltava" && person.settings.queue == "5.1")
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
  /// otherwise why there's nothing to count on, as "Now" says it: today's headline.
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
    // Not out yet, emergency outages instead, updating, and a round that failed with no schedule.
    #expect(try state(days: [ScheduleDay(today, .waiting)]).spiralCentre == .why(.noSchedule))
    #expect(try state(days: [ScheduleDay(today, .emergency)]).spiralCentre == .why(.emergency))
    var noSchedule = try state(days: nil)
    #expect(noSchedule.spiralCentre == .why(.updating))
    noSchedule.lastRound = .failed
    #expect(noSchedule.spiralCentre == .why(.couldNotUpdate))
    // A schedule kept stale: as the header says.
    var stale = try state(days: published)
    stale.lastRound = .failed
    stale.now = recorded + OutagesFeature.staleAge + 60
    #expect(stale.spiralCentre == .why(.couldNotUpdate))
    // A day with a schedule, but none for now, 12:20: no schedule now, as "Now"'s current period says, not none today.
    let noneTillOne = [SlotState](pattern: String(repeating: "?", count: 26) + String(repeating: "X", count: 22))
    #expect(try state(days: [ScheduleDay(today, .published, slots: noneTillOne)]).spiralCentre == .state(.unknown))
  }

  /// "Now" draws today's periods while today has a schedule, a stale one too, whose header says it couldn't update;
  /// otherwise it says why in the tab's words, "No schedule for today" too, as the snail's centre does.
  @Test
  func nowSaysWhyTodayHasNoPeriodsAsTheSnailsCentreDoes() throws {
    let today = KyivDay(recorded)
    let published = [ScheduleDay(today, .published, slots: [SlotState](pattern: "............XXXXX~......XXXXXXX~....XXXXXX~....."))]
    #expect(try state(days: published).whyNoPeriods == nil)
    #expect(try state(days: [ScheduleDay(today, .noOutages)]).whyNoPeriods == nil)
    var stale = try state(days: published)
    stale.lastRound = .failed
    stale.now = recorded + OutagesFeature.staleAge + 60
    #expect(stale.whyNoPeriods == nil)

    var updating = try state(days: nil)
    var failed = updating
    failed.lastRound = .failed
    let withoutToday = [
      try state(days: [ScheduleDay(today, .waiting)]), try state(days: [ScheduleDay(today, .unknown)]),
      try state(days: [ScheduleDay(today, .emergency)]), updating, failed,
    ]
    #expect(withoutToday.map(\.whyNoPeriods) == [.noSchedule, .noSchedule, .emergency, .updating, .couldNotUpdate])
    for state in withoutToday {
      #expect(state.spiralCentre == .why(try #require(state.whyNoPeriods)))
    }
    // Past midnight, a schedule without the new day, after a round that went well: none for today.
    updating.schedule = try OutageSchedule(Reading(days: published), queue: "5.1", source: .poe, fetched: recorded)
    updating.lastRound = .updated
    updating.now = try #require(today.next.time(10))
    #expect(updating.whyNoPeriods == .noSchedule && updating.spiralCentre == .why(.noSchedule))
  }

  /// A day the schedule lacks says how the latest round ended: under way, failed, or, after one that went well, that
  /// there's none for it; a failed one never says the operator published none. As nothing of a schedule without today
  /// shows, the header names the feature rather than say it couldn't update as well.
  @Test
  func aDayTheScheduleLacksSaysHowTheLatestRoundEnded() throws {
    let today = KyivDay(recorded)
    var state = try state(days: [ScheduleDay(today, .noOutages)])
    // 00:10 the next day.
    state.now = try #require(today.next.time(10))
    let day = KyivDay(state.now)
    #expect(state.headline(day) == .updating)
    state.lastRound = .updated
    #expect(state.headline(day) == .noSchedule)
    state.lastRound = .failed
    #expect(state.headline(day) == .couldNotUpdate)
    #expect(state.spiralCentre == .why(.couldNotUpdate))
    // Two days on, stale.
    state.now = try #require(today.next.next.time(9 * 60))
    #expect(state.isStale && state.headline(KyivDay(state.now)) == .couldNotUpdate)
    #expect(!state.keepsStaleSchedule)
  }

  /// The tab says it couldn't update once for the day it shows: a stale schedule says so under the day, but on Tomorrow,
  /// a day it lacks, only the headline does.
  @Test
  func theTabSaysItCouldNotUpdateOnceForTheDayItShows() throws {
    let today = KyivDay(recorded)
    var stale = try state(days: [ScheduleDay(today, .noOutages)])
    stale.lastRound = .failed
    stale.now = recorded + OutagesFeature.staleAge + 60
    #expect(stale.headline(stale.shownDate) == .schedule && stale.footerSaysCouldNotUpdate)
    stale.shownDay = .tomorrow
    #expect(stale.shownDate == today.next)
    #expect(stale.headline(stale.shownDate) == .couldNotUpdate && !stale.footerSaysCouldNotUpdate)
    // With tomorrow's schedule, under it as under today's.
    var withTomorrow = try state(days: [ScheduleDay(today, .noOutages), ScheduleDay(today.next, .noOutages)])
    withTomorrow.lastRound = .failed
    withTomorrow.now = stale.now
    withTomorrow.shownDay = .tomorrow
    #expect(withTomorrow.headline(withTomorrow.shownDate) == .schedule && withTomorrow.footerSaysCouldNotUpdate)
  }

  /// The disclaimer, which calls the schedules ones from open sources, links the operator's schedule page while the
  /// schedule shown is a mirror's, outage-data-ua's, OE_OUTAGE_DATA's or Svitlobot's, and while there is none. The
  /// operator's own hides it, from YASNO as from the operator's site: every source of every operator.
  @Test
  func theDisclaimerLinksTheOperatorsPageUnlessTheScheduleIsTheOperatorsOwn() throws {
    let days = [ScheduleDay(KyivDay(recorded), .noOutages)]
    let mirrors = ["outage-data-ua", "OE_OUTAGE_DATA", "Світлобот"]
    var shown = try state(days: nil)
    for region in Region.all {
      for chosen in region.operators {
        shown.$settings.withLock {
          $0.region = region.id
          $0.operatorID = chosen.id
        }
        shown.schedule = nil
        #expect(shown.disclaimerPage == chosen.schedulePage)
        for source in chosen.sources {
          shown.schedule = try OutageSchedule(Reading(days: days), queue: "1.1", source: source, fetched: recorded)
          #expect(shown.disclaimerPage == (mirrors.contains(source.name) ? chosen.schedulePage : nil), "\(source)")
        }
      }
    }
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

  /// A click on either widget on Home opens the tab: neither has a control of its own.
  @Test
  func aClickOnEitherWidgetOpensTheTab() {
    #expect(OutagesModule.makeHomeWidgets().map(\.opensTab) == [true, true])
  }
}
