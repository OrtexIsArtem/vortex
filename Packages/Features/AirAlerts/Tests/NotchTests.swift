import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's notch and notifications: both settings, both off until the person turns them on.
@MainActor
struct NotchTests {
  @Test
  func notchIndicatorOnlyWhenTheSwitchIsOnWithPriority25() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    let store = harness.makeStore()
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(indicators[AirAlertsFeature.id] == nil)

    await store.send(.notchSwitched(true))
    let indicator = indicators[AirAlertsFeature.id]
    #expect(indicator?.priority == 25)
    #expect(indicator?.leading == [.symbol("megaphone.fill")])
    #expect(indicator?.tint == AirLevel.yellow.colorValue)
    // Poltava raion's alert began at 10:15:22; it is 10:16: under a minute.
    #expect(indicator?.trailing.count == 1)

    await store.send(.notchSwitched(false))
    #expect(indicators[AirAlertsFeature.id] == nil)
    await store.send(.stop)
  }

  /// A saved area the region tree no longer has, as after a renumbering, can't be told about: while the notch or
  /// notifications are on, the notch shows the grey question mark, never nothing, which would read as "no alert"; the
  /// settings ask to choose it again.
  @Test
  func anAreaTheTreeNoLongerHasAsksInTheNotch() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.calm))
    let store = harness.makeStore { $0.$settings.withLock { $0.area = "99999" } }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.areaIsGone)
    #expect(indicators[AirAlertsFeature.id] == nil)

    for (notch, notify) in [(true, false), (false, true)] {
      await store.send(.notchSwitched(notch))
      await store.send(.notificationsSwitched(notify))
      #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone")])
      #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
      #expect(indicators[AirAlertsFeature.id]?.tint == nil)
    }
    await store.send(.notificationsSwitched(false))
    #expect(indicators[AirAlertsFeature.id] == nil)

    // Chosen again, with the notch on: the area's own indicator, calm in live data, with no ears.
    await store.send(.notchSwitched(true))
    await store.send(.areaChosen("1060"))
    #expect(!store.state.areaIsGone)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])
    await store.send(.stop)
  }

  /// Every duration is written one way, so an hour reads alike everywhere, "12 hr 46 min", «12 год 46 хв»: the notch
  /// as the tab's card and list, and an alert of a day or more, "24 hr+", in the same words. The cases run one after
  /// the other: they share the notch indicators.
  @Test(.serialized, arguments: [("2026-12-01T21:30:00Z", false), ("2026-11-30T10:00:00Z", true)])
  func theNotchWritesDurationsAsTheTabDoes(since: String, isLongRunning: Bool) async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([("109", "AIR", ["Red"], since)])))
    let store = harness.makeStore { $0.$settings.withLock { $0.showsInNotch = true } }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    // 12 h 46 min before 10:16; or two days, which read as a day and more.
    let text = isLongRunning ? Duration.seconds(24 * 60 * 60).alertText : Duration.seconds(12 * 60 * 60 + 46 * 60).alertText
    #expect(text.hasSuffix("+") == isLongRunning)
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text(text)])
    await store.send(.stop)
  }

  /// A line never ends between a number and its unit, as «1 / год 12 хв» did on a Small widget: a non-breaking space
  /// joins them in whatever language, and a plain one still parts the units.
  @Test
  func aNumberKeepsToItsUnit() {
    let durations = [Duration.seconds(45), .seconds(72 * 60), .seconds(25 * 60 * 60)]
    for text in durations.flatMap({ [$0.alertText, $0.ageText] }) {
      #expect(text.contains("\u{A0}") && text.firstMatch(of: /\d[ ]/) == nil, "\(text)")
    }
    #expect(Duration.seconds(72 * 60).alertText.split(separator: " ").count == 2)
  }

  @Test
  func notificationsAskThePermissionOnlyWhenTurnedOn() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    let store = harness.makeStore()
    @Shared(.permissionStatuses) var statuses
    $statuses.withLock { $0[.notifications] = .notGranted }

    await store.send(.start)
    await store.receive(\.answered)
    #expect(harness.pages.value.isEmpty)

    await store.send(.notificationsSwitched(true))
    await store.send(.notificationsSwitched(false))
    await harness.pass(1)
    #expect(harness.pages.value == [.notifications])

    // Allowed already, now or from the next launch, as the row's switch shows: turning it on asks nothing.
    for status in [PermissionStatus.granted, .grantedAfterRestart] {
      $statuses.withLock { $0[.notifications] = status }
      await store.send(.notificationsSwitched(false))
      await store.send(.notificationsSwitched(true))
    }
    await harness.pass(1)
    #expect(harness.pages.value == [.notifications])
    #expect(AirAlertsModule.permissionNeeds.map(\.isOptional) == [true])
    await store.send(.stop)
  }

  // MARK: - News, as the feature posts it and the notch shows it (the rule itself: NewsTests)

  /// A red alert stands on Poltava oblast; then Poltava raion declares a yellow one: the start is posted, and the notch
  /// alarms, at the level the hromada's status shows, red, not the yellow that arrived. Its end is posted, and flashes
  /// the notch green.
  @Test
  func aStartIsPostedAtTheLevelTheStatusShows() async {
    let harness = Harness()
    let oblast = ("19", "AIR", ["Red"] as [String]?, "2026-12-02T10:10:00Z")
    let raion = ("109", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren([oblast])), Harness.siren(Fixture.siren([oblast, raion]), etag: "\"b\""),
      Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(harness.posted.value.isEmpty)

    await harness.pass(11)
    let name = Fixture.regions.regions["1060"]?.shownName ?? "-"
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.first?.hasSuffix(" · \(AirLevel.red.name) · \(name)") == true)
    #expect(store.state.alarms == 1 && store.state.news.alarmLevel == .red)
    #expect(indicators[AirAlertsFeature.id]?.alarm == 1)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.red.colorValue)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.red.colorValue)

    await harness.pass(11)
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(harness.posted.value.last?.hasSuffix(" · \(name)") == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirAlertsFeature.allClear)
    await store.send(.stop)
  }

  /// Dnipropetrovsk oblast, 9: Kryvyi Rih raion, 46, goes red and Dniprovskyi, 44, yellow at once. The start names a
  /// part at the level it states, red, though Dniprovskyi comes first in the picker's order. Then Synelnykivskyi, 48,
  /// goes yellow while Kryvyi Rih stays red: what started is yellow, and so is the level it states.
  @Test
  func aPartStartNamesAPartAtTheLevelItStates() async {
    let harness = Harness()
    let tree = Fixture.regions
    let red = ("46", "AIR", ["Red"] as [String]?, "2026-12-02T10:16:05Z")
    let yellow = ("44", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    let more = ("48", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:20Z")
    harness.answer(
      Harness.alerts, Harness.siren(Harness.calm),
      Harness.siren(Fixture.siren([red, yellow]), etag: "\"2\""), Harness.siren(Fixture.siren([red, yellow, more]), etag: "\"3\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.area = "9" }
    }
    await store.send(.start)
    await store.receive(\.answered)
    let name = { (id: RegionID) in tree.regions[id]?.shownName ?? id }
    let partial = "\(AirAlertsFeature.startNotification) \(Region.Kind.oblast.partialAlert)"
    #expect(tree.places.firstIndex { $0.id == "44" } ?? 0 < tree.places.firstIndex { $0.id == "46" } ?? 0)

    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .partial(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.last?.hasPrefix("\(partial) · \(AirLevel.red.name) · \(name("46"))") == true)
    #expect(harness.posted.value.last?.contains(name("44")) == false)

    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .partial(.red))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last == "\(partial) · \(AirLevel.yellow.name) · \(name("48"))")
    // The notch alarms at the place's level, as its status shows it.
    #expect(store.state.news.alarmLevel == .red)
    await store.send(.stop)
  }

  /// Poltava raion, 109: Poltava's hromada, inside it, is a part; the oblast's alert over it makes it all of the raion.
  @Test
  func aRaionStartsWithAHromadaInsideIt() async {
    let harness = Harness()
    let hromada = ("1060", "AIR", ["Red"] as [String]?, "2026-12-02T10:16:05Z")
    let oblast = ("19", "AIR", ["Red"] as [String]?, "2026-12-02T10:16:30Z")
    harness.answer(
      Harness.alerts, Harness.siren(Harness.calm),
      Harness.siren(Fixture.siren([hromada]), etag: "\"h\""), Harness.siren(Fixture.siren([hromada, oblast]), etag: "\"o\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.area = "109" }
    }
    await store.send(.start)
    await store.receive(\.answered)

    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .partial(.red))
    let poltava = Fixture.regions.regions["1060"]?.shownName ?? "-"
    #expect(harness.posted.value == ["\(AirAlertsFeature.startNotification) \(Region.Kind.raion.partialAlert) · \(AirLevel.red.name) · \(poltava)"])
    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 2 && store.state.alarms == 2)
    await store.send(.stop)
  }

  /// siren.pp.ua lags, its snapshots 90 s old: calm, then the next lists a red alert over the hromada. Late data may
  /// start an alert: it is posted once, and the notch shows it in red with its time, never "?". Late data never ends it.
  @Test
  func aStartSeenInLateDataIsNews() async {
    let harness = Harness()
    let red = Fixture.siren([("109", "AIR", ["Red"], "2026-12-02T10:16:00Z")])
    harness.answer(Harness.alerts, Harness.siren(Harness.calm, age: 90), Harness.siren(red, etag: "\"r\"", age: 90))
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)

    await harness.pass(11)
    #expect(store.state.reading == .delayed)
    #expect(store.state.areaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(store.state.alarms == 1)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing.isEmpty == false)
    #expect(indicators[AirAlertsFeature.id]?.trailing != [.text("?")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.red.colorValue)

    // A minute more of the same late answers is no more news.
    await harness.pass(60)
    #expect(store.state.reading == .delayed)
    #expect(harness.posted.value.count == 1)
    #expect(store.state.alarms == 1 && store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.red.colorValue)
    await store.send(.stop)
  }

  /// A gap in the data: Crimea's alert since 2022 is missing from one answer, then back with the same start. Its start
  /// is posted again, at its level, once, without the notch's alarm, which counts only fresh alerts.
  @Test
  func aDaysAlertBackIsPostedWithoutTheAlarm() async {
    let harness = Harness()
    let crimea = Fixture.siren([("9999", "AIR", ["Red"], "2022-12-10T22:22:00Z")])
    harness.answer(Harness.alerts, Harness.siren(crimea), Harness.siren(Harness.calm, etag: "\"c\""), Harness.siren(crimea, etag: "\"b\""))
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.area = "9999" }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    await harness.pass(11)
    #expect(harness.posted.value.count == 1 && store.state.endFlashes == 1)

    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.last?.contains(AirLevel.longRunning.name) == true)
    #expect(store.state.alarms == 0 && indicators[AirAlertsFeature.id]?.alarm == nil)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    await store.send(.stop)
  }

  /// The notch reads the alerts over the place as its status does, with no news: Pokrovska's hromada, 353, under its own
  /// alert since September, in the darker red of an alert of a day; Dnipropetrovsk oblast, 9, calm, as that alert and
  /// Chervonohryhorivka's (356) are on parts of it, background; Poltava's hromada under its raion's red, 23 h 59 min
  /// 30 s old at the start, in red, then in the darker red once it turns a day old. The cases run one after the other:
  /// they share the notch indicators.
  @Test(.serialized, arguments: [
    ("353", [("353", "AIR", ["Yellow"], "2026-09-17T10:06:09Z"), ("356", "AIR", ["Yellow"], "2026-09-17T10:06:55Z")], .longRunning, .longRunning),
    ("9", [("353", "AIR", ["Yellow"], "2026-09-17T10:06:09Z"), ("356", "AIR", ["Yellow"], "2026-09-17T10:06:55Z")], nil, nil),
    ("1060", [("109", "AIR", ["Red"], "2026-12-01T10:16:30Z")], .red, .longRunning),
  ] as [(RegionID, [(RegionID, String, [String]?, String)], AirLevel?, AirLevel?)])
  func theNotchReadsTheAlertsAsTheStatusDoes(
    place: RegionID, alerts: [(RegionID, String, [String]?, String)], first: AirLevel?, later: AirLevel?
  ) async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren(alerts)), Harness.notModified())
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.area = place }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(indicators[AirAlertsFeature.id]?.leading == (first == nil ? [] : [.symbol("megaphone.fill")]))
    #expect(indicators[AirAlertsFeature.id]?.tint == first?.colorValue)

    await harness.pass(40)
    #expect(store.state.reading == .live)
    #expect(indicators[AirAlertsFeature.id]?.tint == later?.colorValue)
    #expect(harness.posted.value.isEmpty && store.state.alarms == 0 && store.state.endFlashes == 0)
    await store.send(.stop)
  }

  /// A relaunch reads the tree and the map again, here for a second, while siren.pp.ua would answer at once. Its first
  /// answer counts only with the tree: a red alert over the hromada is in the notch as soon as it comes.
  @Test
  func aRedFirstAnswerAfterARelaunchShowsAtOnce() async {
    let harness = Harness()
    harness.readTakes = .seconds(1)
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([("109", "AIR", ["Red"], "2026-12-02T10:10:00Z")])))
    let store = harness.makeStore(relaunched)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await harness.clock.advance(by: .seconds(1))
    await store.receive(\.answered, timeout: .seconds(30))
    #expect(store.state.reading == .live)
    #expect(store.state.areaStatus?.air == .alert(.red))
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.red.colorValue)
    await store.send(.stop)
  }

  /// The same relaunch, its first answer calm and the next one red: the red one is a start.
  @Test
  func aStartAfterACalmFirstAnswerAfterARelaunchIsPosted() async {
    let harness = Harness()
    harness.readTakes = .seconds(1)
    let red = Fixture.siren([("109", "AIR", ["Red"], "2026-12-02T10:16:05Z")])
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), Harness.siren(red, etag: "\"r\""))
    let store = harness.makeStore(relaunched)
    await store.send(.start)
    await harness.clock.advance(by: .seconds(1))
    await store.receive(\.answered, timeout: .seconds(30))
    #expect(harness.posted.value.isEmpty)

    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(store.state.alarms == 1)
    await store.send(.stop)
  }

  /// Another place's alerts are no news: Lviv's hromada, 845, calm, is swapped for Poltava's, under its raion's yellow
  /// alert, which starts no alarm and posts nothing; a red one on Poltava oblast after that is a start.
  @Test
  func anotherPlacesAlertsAreNoNews() async {
    let harness = Harness()
    let red = ("19", "AIR", ["Red"] as [String]?, "2026-12-02T10:16:05Z")
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.siren(Fixture.siren([red]), etag: "\"r\""))
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.area = "845" }
    }
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.areaStatus?.air == .calm)

    await store.send(.areaChosen("1060"))
    #expect(store.state.areaStatus?.air == .alert(.yellow))
    #expect(harness.posted.value.isEmpty && store.state.alarms == 0 && store.state.news.alarmLevel == nil)
    await harness.pass(11)
    #expect(harness.posted.value.count == 1 && store.state.alarms == 1)
    await store.send(.stop)
  }

  /// What a run saw never outlives it: one sees Poltava raion's yellow alert, the feature stops and starts again, and the
  /// next run's first answer is calm. A first answer only tells what is seen, so no all clear comes for the alert the
  /// run before saw.
  @Test
  func aRestartForgetsWhatTheLastRunSaw() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.siren(Harness.calm, etag: "\"c\""))
    let store = harness.makeStore(watching)
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.areaStatus?.air == .alert(.yellow))

    await store.send(.stop)
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.areaStatus?.air == .calm)
    #expect(harness.posted.value.isEmpty && store.state.endFlashes == 0)
    await store.send(.stop)
  }

  /// A relaunched app with the notch and notifications on: nothing read yet.
  private func relaunched(_ state: inout AirAlertsFeature.State) {
    watching(&state)
    state.regions = nil
    state.map = nil
  }

  /// The notch and notifications on.
  private func watching(_ state: inout AirAlertsFeature.State) {
    state.$settings.withLock {
      $0.showsInNotch = true
      $0.notifies = true
    }
  }
}
