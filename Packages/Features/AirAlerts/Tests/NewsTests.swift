import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's news, never by duration: a start when a region over the hromada newly carries an air alert or the level
/// over it rises from yellow to red, from live or late data; an end once the last fresh one over it ends, or one of a
/// day that its status shows, leaving it calm, from live data only. A day passing, a source's new start time and a
/// switch of source are no news.
@MainActor
struct NewsTests {
  /// A yellow alert comes over Poltava's hromada, then the level rises to red: on the same alert, or as a red alert on
  /// the oblast. Red means "to the shelter at once" (resolution No. 1092), so each is a start, with its level. The cases
  /// run one after the other: they share the test's notch indicators.
  @Test(.serialized, arguments: [false, true])
  func aRiseFromYellowToRedIsAStart(onTheOblast: Bool) async {
    let harness = Harness()
    let yellow = Fixture.siren([("109", "AIR", ["Yellow"], "2026-12-02T10:16:05Z")])
    let red = onTheOblast
      ? Fixture.siren([("109", "AIR", ["Yellow"], "2026-12-02T10:16:05Z"), ("19", "AIR", ["Red"], "2026-12-02T10:16:30Z")])
      : Fixture.siren([("109", "AIR", ["Yellow", "Red"], "2026-12-02T10:16:30Z")])
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), Harness.siren(yellow, etag: "\"y\""), Harness.siren(red, etag: "\"r\""))
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(11)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.last?.contains(AirLevel.yellow.name) == true)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.last?.contains(AirLevel.red.name) == true)
    #expect(store.state.alarms == 2)
    #expect(indicators[AirAlertsFeature.id]?.alarm == store.state.alarms)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.red.colorValue)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.red.colorValue)
    await store.send(.stop)
  }

  /// Lypetska hromada (1284) has stood under an air alert of its own since March, as in the capture of 2 December; then
  /// its raion, 124, declares a new red one: a region over the hromada newly carries an alert, which is a start.
  @Test
  func aNewAlertOverAStandingOneIsAStart() async {
    let harness = Harness()
    let standing = ("1284", "AIR", ["Red"] as [String]?, "2026-03-10T14:01:38Z")
    let raion = ("124", "AIR", ["Red"] as [String]?, "2026-12-02T10:16:10Z")
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([standing])), Harness.siren(Fixture.siren([standing, raion]), etag: "\"b\""))
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "1284" }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))

    await harness.pass(12)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.first?.contains(AirLevel.red.name) == true)
    #expect(store.state.alarms == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == store.state.alarms)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.red.colorValue)
    await store.send(.stop)
  }

  /// A red alert of a day or more, which the card ranks below yellow, stands on the hromada itself, as over Lypetska
  /// (1284), or on its oblast, as Luhansk's over Svatove (813), both in the capture of 2 December. The raion declares a
  /// yellow alert, then red: each is a start, the rise at red. The cases run one after the other: they share settings.
  @Test(.serialized, arguments: [("1284", "1284", "124"), ("813", "16", "85")])
  func aRiseUnderALongRunningRedIsAStart(hromada: RegionID, standingOn region: RegionID, raion: RegionID) async {
    let harness = Harness()
    let standing = (region, "AIR", ["Red"] as [String]?, "2026-11-02T02:06:27Z")
    let yellow = (raion, "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    let red = (raion, "AIR", ["Red"] as [String]?, "2026-12-02T10:16:30Z")
    harness.answer(
      Harness.alerts,
      Harness.siren(Fixture.siren([standing])),
      Harness.siren(Fixture.siren([standing, yellow]), etag: "\"y\""),
      Harness.siren(Fixture.siren([standing, red]), etag: "\"r\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = hromada }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    #expect(harness.posted.value.count == 1)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.contains(AirLevel.red.name) == true)
    #expect(store.state.alarms == 2 && store.state.alarmLevel == .red)
    await store.send(.stop)
  }

  /// A red alert stands on Poltava oblast; then Poltava raion declares a yellow one. The start carries the level the
  /// hromada's card shows, red, not the yellow that arrived.
  @Test
  func aStartCarriesTheLevelTheCardShows() async {
    let harness = Harness()
    let oblast = ("19", "AIR", ["Red"] as [String]?, "2026-12-02T10:10:00Z")
    let raion = ("109", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([oblast])), Harness.siren(Fixture.siren([oblast, raion]), etag: "\"b\""))
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(harness.posted.value.isEmpty)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.contains(AirLevel.red.name) == true)
    #expect(store.state.alarmLevel == .red)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.red.colorValue)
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
    await store.receive(\.primaryAnswered)

    await harness.pass(11)
    #expect(store.state.reading == .delayed)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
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

  /// siren.pp.ua shows Poltava raion's alert as yellow, then goes offline; alerts.in.ua, standing in, gives the same
  /// alert no level, which reads red. The first answer after a switch weighs presence alone: no start, then or later.
  @Test
  func aSwitchsOtherLevelIsNoStart() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([("109", "AIR", ["Yellow"], "2026-12-02T10:15:00Z")])), .failed)
    let noLevel = Data(#"{"alerts": [{"location_uid": "109", "alert_type": "air_raid", "started_at": "2026-12-02T10:15:00.000Z"}]}"#.utf8)
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: noLevel)))
    let store = harness.makeStore(watching)
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(55)
    #expect(harness.times(Harness.fallback).count == 2)
    #expect(store.state.source == .fallback)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.alarms == 0)
    await store.send(.stop)
  }

  /// A red alert over Poltava raion, 23 h 59 min 30 s old at the start, goes on past a day: nothing ends.
  @Test
  func anAlertTurningADayOldIsNoNews() async {
    let harness = Harness()
    let day = Fixture.siren([("109", "AIR", ["Red"], "2026-12-01T10:16:30Z")])
    harness.answer(Harness.alerts, Harness.siren(day), Harness.notModified())
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.red.colorValue)

    await harness.pass(40)
    #expect(store.state.reading == .live)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.endFlashes == 0)
    // The notch keeps it, in the darker red of an alert of a day.
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.longRunning.colorValue)
    await store.send(.stop)
  }

  /// A yellow alert over Poltava raion starts 23 h 59 min 50 s after it was declared, so the notch alarms; it turns a
  /// day old, then ends. No fresh alert is left once it turns a day old: the alarm ends then, unflashed, as a day
  /// passing is no news. The hromada's status still shows the alert of a day, so its end is the all clear.
  @Test
  func anAlarmEndsOnceNoFreshAlertIsLeft() async {
    let harness = Harness()
    let day = Fixture.siren([("109", "AIR", ["Yellow"], "2026-12-01T10:16:21Z")])
    harness.answer(
      Harness.alerts, Harness.siren(Harness.calm), Harness.siren(day, etag: "\"d\""), Harness.notModified(),
      Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(11)
    #expect(harness.posted.value.count == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == 1)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.yellow.colorValue)
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    #expect(harness.posted.value.count == 1 && store.state.endFlashes == 0)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    await store.send(.stop)
  }

  /// siren.pp.ua bumps the start of Luhansk oblast's alert of a month, so it reads fresh, then it reads a month old
  /// again: it never stopped covering Svatove's hromada, so neither is news.
  @Test
  func aBumpedStartIsNoNews() async {
    let harness = Harness()
    let month = Fixture.siren([("16", "AIR", ["Red"], "2026-11-02T02:06:27Z")])
    let bumped = Fixture.siren([("16", "AIR", ["Red"], "2026-12-02T10:16:05Z")])
    harness.answer(Harness.alerts, Harness.siren(month), Harness.siren(bumped, etag: "\"b\""), Harness.siren(month, etag: "\"c\""))
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "813" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))

    await harness.pass(12)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.alarms == 0 && store.state.endFlashes == 0)
    await store.send(.stop)
  }

  /// The sources date one alert differently: siren.pp.ua 20 h ago, alerts.in.ua 25 h ago, at its level or at red, a
  /// level higher. alerts.in.ua stands in, and answers twice: the alert never stopped, so nothing is posted, as an alert
  /// at its level or higher on its region holds it on. The cases run one after the other: they share settings.
  @Test(.serialized, arguments: ["yellow", "red"])
  func aSwitchOfStartTimesIsNoNews(level: String) async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    let siren = Fixture.siren([("109", "AIR", ["Yellow"], "2026-12-01T14:16:00Z")])
    harness.answer(Harness.alerts, Harness.siren(siren), .failed)
    let active = Data(#"{"alerts": [{"location_uid": "109", "alert_type": "air_raid", "alert_level": "\#(level)", "started_at": "2026-12-01T09:16:00.000Z"}]}"#.utf8)
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: active)))
    let store = harness.makeStore(watching)
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))

    await harness.pass(55)
    #expect(harness.times(Harness.fallback).count == 2)
    #expect(store.state.source == .fallback)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.alarms == 0 && store.state.endFlashes == 0)
    await store.send(.stop)
  }

  /// siren.pp.ua shows Poltava raion's alert and goes offline; alerts.in.ua stands in, its first answer without that
  /// alert, then goes offline too; siren.pp.ua comes back with the alert. A switch never ends an alert, so neither an end
  /// nor a second start is posted.
  @Test
  func aSwitchOfSourceNeverPostsAnEnd() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed, .failed, .failed)
    let crimea = Data(#"{"alerts": [{"location_uid": "29", "alert_type": "air_raid", "alert_level": "red", "started_at": "2022-12-10T22:22:00.000Z"}]}"#.utf8)
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: crimea)), .failed)
    let store = harness.makeStore(watching)
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(35)
    #expect(harness.times(Harness.fallback).count == 1)
    #expect(store.state.source == .fallback)
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.endFlashes == 0)

    // siren.pp.ua answers again from 131 s, and is back at its third answer, at 153 s.
    harness.answer(Harness.alerts, Harness.siren(Harness.morning, etag: "\"z\""))
    await harness.pass(200)
    #expect(store.state.source == .primary)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.alarms == 0 && store.state.endFlashes == 0)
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
    await store.receive(\.primaryAnswered, timeout: .seconds(30))
    #expect(store.state.reading == .live)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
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
    await store.receive(\.primaryAnswered, timeout: .seconds(30))
    #expect(harness.posted.value.isEmpty)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(store.state.alarms == 1)
    await store.send(.stop)
  }

  /// Kyiv oblast, 14, chosen: we don't know which part of it the person is in, so a part counts. A start when a raion
  /// goes on alert, when another does, and when the alert grows to all of it, each saying where; none for a raion more
  /// while all of it is under alert, nor while parts clear; one all clear, once none is left.
  @Test
  func anOblastStartsWithAPartAndClearsOnlyOnceAllOfItIsCalm() async {
    let harness = Harness()
    let tree = Fixture.regions
    let since = "2026-12-02T10:16:05Z"
    func yellow(_ regions: [RegionID]) -> Outcome {
      Harness.siren(Fixture.siren(regions.map { ($0, "AIR", ["Yellow"], since) }), etag: "\"\(regions.joined())\"")
    }
    harness.answer(
      Harness.alerts, Harness.siren(Harness.calm),
      yellow(["75"]), yellow(["75", "74"]), yellow(["75", "74", "14"]), yellow(["75", "74", "14", "73"]),
      yellow(["75", "74"]), yellow(["74"]), Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "14" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    let name = { (id: RegionID) in tree.regions[id]?.shownName ?? id }
    let partial = "\(AirAlertsFeature.startNotification) \(Region.Kind.oblast.partialAlert) · \(AirLevel.yellow.name)"

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.yellow))
    #expect(harness.posted.value == ["\(partial) · \(name("75"))"])
    await harness.pass(11)
    #expect(harness.posted.value.last == "\(partial) · \(name("74"))")
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    #expect(harness.posted.value.count == 3)
    #expect(harness.posted.value.last?.hasSuffix("\(AirLevel.yellow.name) · \(name("14"))") == true)
    #expect(harness.posted.value.last?.contains(Region.Kind.oblast.partialAlert) == false)

    await harness.pass(33)
    #expect(store.state.hromadaStatus?.air == .partial(.yellow))
    #expect(harness.posted.value.count == 3 && store.state.alarms == 3)
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(harness.posted.value.count == 4)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(harness.posted.value.last?.hasSuffix(" · \(name("14"))") == true)
    #expect(store.state.endFlashes == 1)
    await store.send(.stop)
  }

  /// Poltava oblast, 19: three of its four raions go on alert at once, the first named in the picker's order and the
  /// others counted; the fourth makes it all of the oblast, which is a start of its own.
  @Test
  func partsStartingAtOnceNameTheFirstAndCountTheRest() async {
    let harness = Harness()
    let tree = Fixture.regions
    let three: [RegionID] = ["106", "107", "108"]
    let four = Fixture.siren((three + ["109"]).map { ($0, "AIR", ["Red"], "2026-12-02T10:16:30Z") })
    harness.answer(
      Harness.alerts, Harness.siren(Harness.calm),
      Harness.siren(Fixture.siren(three.map { ($0, "AIR", ["Red"], "2026-12-02T10:16:05Z") }), etag: "\"3\""),
      Harness.siren(four, etag: "\"4\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "19" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(11)
    let named = tree.places.filter { three.contains($0.id) }.shownNames
    #expect(named?.hasPrefix(tree.regions["107"]?.shownName ?? "-") == true)
    #expect(harness.posted.value == [
      "\(AirAlertsFeature.startNotification) \(Region.Kind.oblast.partialAlert) · \(AirLevel.red.name) · \(named ?? "-")",
    ])
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasSuffix("\(AirLevel.red.name) · \(tree.regions["19"]?.shownName ?? "-")") == true)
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
      $0.$settings.withLock { $0.hromada = "9" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    let name = { (id: RegionID) in tree.regions[id]?.shownName ?? id }
    let partial = "\(AirAlertsFeature.startNotification) \(Region.Kind.oblast.partialAlert)"
    #expect(tree.places.firstIndex { $0.id == "44" } ?? 0 < tree.places.firstIndex { $0.id == "46" } ?? 0)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.red))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.last?.hasPrefix("\(partial) · \(AirLevel.red.name) · \(name("46"))") == true)
    #expect(harness.posted.value.last?.contains(name("44")) == false)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.red))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last == "\(partial) · \(AirLevel.yellow.name) · \(name("48"))")
    // The notch alarms at the place's level, as its card shows it.
    #expect(store.state.alarmLevel == .red)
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
      $0.$settings.withLock { $0.hromada = "109" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.red))
    let poltava = Fixture.regions.regions["1060"]?.shownName ?? "-"
    #expect(harness.posted.value == ["\(AirAlertsFeature.startNotification) \(Region.Kind.raion.partialAlert) · \(AirLevel.red.name) · \(poltava)"])
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.red))
    #expect(harness.posted.value.count == 2 && store.state.alarms == 2)
    await store.send(.stop)
  }

  /// Alerts of a day or more never notify: one on a hromada of Dnipropetrovsk oblast, 9, newly seen, is no start, and
  /// leaves the oblast calm. Under Luhansk oblast's alert of a month, 16, a fresh one on Svatove raion, 85, is a start in
  /// a part of it, and its end the all clear: the alert of a month is background, though the oblast reads under it.
  @Test
  func aDaysAlertInsideIsNoNewsAndAFreshOneUnderADaysIs() async {
    let harness = Harness()
    let month = ("16", "AIR", ["Red"] as [String]?, "2026-11-02T02:06:27Z")
    let svatove = ("85", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren([month])),
      Harness.siren(Fixture.siren([month, ("353", "AIR", ["Yellow"], "2026-09-17T12:19:54Z")]), etag: "\"d\""),
      Harness.siren(Fixture.siren([month, svatove]), etag: "\"s\""), Harness.siren(Fixture.siren([month]), etag: "\"m\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "9" }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(harness.posted.value.isEmpty)

    await store.send(.hromadaChosen("16"))
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.yellow))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix("\(AirAlertsFeature.startNotification) \(Region.Kind.oblast.partialAlert)") == true)
    #expect(indicators[AirAlertsFeature.id]?.alarm == store.state.alarms)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    await store.send(.stop)
  }

  /// Pokrovska (353) and Chervonohryhorivka (356), two hromadas of Nikopol raion, 47, in Dnipropetrovsk oblast, 9, have
  /// stood under air alerts of their own since September, as in every capture: background. Each area reads calm; a fresh
  /// alert on a part of it, Kryvyi Rih raion, 46, or Nikopol's hromada, 351, is a start; its end is the all clear, and
  /// the alarm ends. The cases run one after the other: they share the notch indicators.
  @Test(.serialized, arguments: [("9", "46"), ("47", "351")])
  func aDaysAlertOnAPartIsBackground(place: RegionID, part: RegionID) async {
    let harness = Harness()
    let days: [(RegionID, String, [String]?, String)] = [
      ("353", "AIR", ["Yellow"], "2026-09-17T10:06:09Z"), ("356", "AIR", ["Yellow"], "2026-09-17T10:06:55Z"),
    ]
    let fresh = days + [(part, "AIR", ["Yellow"], "2026-12-02T10:16:05Z")]
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren(days)),
      Harness.siren(Fixture.siren(fresh), etag: "\"f\""), Harness.siren(Fixture.siren(days), etag: "\"d\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = place }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    let name = { (id: RegionID) in Fixture.regions.regions[id]?.shownName ?? id }
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.yellow))
    let partial = Fixture.regions.regions[place]?.kind.partialAlert ?? "-"
    #expect(harness.posted.value == ["\(AirAlertsFeature.startNotification) \(partial) · \(AirLevel.yellow.name) · \(name(part))"])
    #expect(indicators[AirAlertsFeature.id]?.alarm == 1)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.yellow.colorValue)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(harness.posted.value.last?.hasSuffix(" · \(name(place))") == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])
    await store.send(.stop)
  }

  /// Pokrovska's hromada, 353, under its own alert since September, reads as today: under an alert of a day, in the
  /// notch too. Nikopol raion's fresh alert over it is a start; its end is the all clear, as the alert of a day is
  /// background, and the hromada reads under that alert again.
  @Test
  func aHromadaUnderItsOwnDaysAlertReadsAsToday() async {
    let harness = Harness()
    let own = ("353", "AIR", ["Yellow"] as [String]?, "2026-09-17T10:06:09Z")
    let raion = ("47", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren([own])),
      Harness.siren(Fixture.siren([own, raion]), etag: "\"r\""), Harness.siren(Fixture.siren([own]), etag: "\"o\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "353" }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.longRunning.colorValue)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(indicators[AirAlertsFeature.id]?.alarm == 1)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.longRunning.colorValue)
    await store.send(.stop)
  }

  /// An alert of a day that the place's status shows ends as a fresh one does, with the all clear and a green flash,
  /// though it never alarmed: over Pokrovska's hromada, 353, its own since September; over Crimea, 9999, its own since
  /// 2022; over Luhansk oblast, 16, its own since November, beside one on Svatove's hromada, 813, which alone leaves the
  /// oblast calm, so its end later is no news; over Verkhovyna raion, 67, those on its three hromadas, which cover it
  /// together. The cases run one after the other: they share the notch indicators.
  @Test(.serialized, arguments: [
    ("353", ["353"], "2026-09-17T10:06:09Z", nil), ("9999", ["9999"], "2022-12-10T22:22:00Z", nil),
    ("16", ["16"], "2026-11-01T22:11:31Z", "813"), ("67", ["620", "621", "622"], "2026-10-01T08:00:00Z", nil),
  ] as [(RegionID, [RegionID], String, RegionID?)])
  func aDaysAlertTheStatusShowsEndsWithTheAllClear(place: RegionID, on regions: [RegionID], since: String, part: RegionID?) async {
    let harness = Harness()
    let own = regions.map { ($0, "AIR", ["Red"] as [String]?, since) }
    let background = part.map { [($0, "AIR", ["Yellow"] as [String]?, "2026-09-20T08:00:00Z")] } ?? []
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren(own + background)),
      Harness.siren(Fixture.siren(background), etag: "\"b\""), Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = place }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    let name = Fixture.regions.regions[place]?.shownName ?? "-"
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(harness.posted.value.last?.hasSuffix(" · \(name)") == true)
    #expect(store.state.endFlashes == 1 && store.state.alarms == 0)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirAlertsFeature.allClear)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(harness.posted.value.count == 1 && store.state.endFlashes == 1)
    await store.send(.stop)
  }

  /// A gap in the data: Crimea's alert since 2022 is missing from one answer, then back with the same start. Its end
  /// was posted, so its start is posted again, as the person would otherwise believe it over: once, without the
  /// notch's alarm, which counts only fresh alerts. Its end, when it goes again, is posted again.
  @Test
  func anAlertBackAfterItsAllClearIsAStartAgain() async {
    let harness = Harness()
    let crimea = Fixture.siren([("9999", "AIR", ["Red"], "2022-12-10T22:22:00Z")])
    harness.answer(
      Harness.alerts, Harness.siren(crimea), Harness.siren(Harness.calm, etag: "\"c\""), Harness.siren(crimea, etag: "\"b\""),
      Harness.notModified(), Harness.siren(Harness.calm, etag: "\"e\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "9999" }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(11)
    #expect(harness.posted.value.count == 1 && store.state.endFlashes == 1)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.last?.contains(AirLevel.longRunning.name) == true)
    #expect(store.state.alarms == 0 && indicators[AirAlertsFeature.id]?.alarm == nil)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])

    await harness.pass(11)
    #expect(harness.posted.value.count == 2)
    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .calm)
    #expect(harness.posted.value.count == 3)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(store.state.endFlashes == 2)
    await store.send(.stop)
  }

  /// Crimea's alert since 2022 ends: the all clear. A fresh yellow one on Crimea starts and alarms the notch; the next
  /// answer drops it and brings the alert of 2022 back. Its start is posted, and the alarm ends at once, as no fresh
  /// alert is left, rather than at a next answer that may never come.
  @Test
  func anAlarmEndsAsADaysAlertComesBackInAFreshOnesPlace() async {
    let harness = Harness()
    let crimea = ("9999", "AIR", ["Red"] as [String]?, "2022-12-10T22:22:00Z")
    let fresh = ("9999", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:05Z")
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren([crimea])), Harness.siren(Harness.calm, etag: "\"c\""),
      Harness.siren(Fixture.siren([fresh]), etag: "\"f\""), Harness.siren(Fixture.siren([crimea]), etag: "\"b\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "9999" }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(22)
    #expect(harness.posted.value.count == 2)
    #expect(indicators[AirAlertsFeature.id]?.alarm == 1)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .alert(.longRunning))
    #expect(harness.posted.value.count == 3)
    #expect(harness.posted.value.last?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.last?.contains(AirLevel.longRunning.name) == true)
    #expect(store.state.alarms == 1 && store.state.alarmLevel == nil)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
    await store.send(.stop)
  }

  /// An alert back is a start only once its own end was posted, and once per end. Pokrovska's hromada, 353, is under its
  /// own alert since September: the all clear posts its end, or that of a red level declared on it, another alert with
  /// another start. Nikopol raion, 47, declares a fresh one, Pokrovska's back with it if it went: one start. Pokrovska's
  /// then drops out while the raion's is on, which holds its end back, and comes back: no news. The cases run one after
  /// the other: they share settings.
  @Test(.serialized, arguments: [false, true])
  func anAlertBackIsAStartOnlyAfterItsOwnEndWasPosted(redLevel: Bool) async {
    let harness = Harness()
    let pokrovska = ("353", "AIR", ["Yellow"] as [String]?, "2026-09-17T10:06:09Z")
    let red = ("353", "AIR", ["Red"] as [String]?, "2026-12-02T10:15:30Z")
    let raion = ("47", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:20Z")
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren(redLevel ? [pokrovska, red] : [pokrovska])),
      Harness.siren(Fixture.siren(redLevel ? [pokrovska] : []), etag: "\"e\""),
      Harness.siren(Fixture.siren([pokrovska, raion]), etag: "\"r\""), Harness.siren(Fixture.siren([raion]), etag: "\"g\""),
      Harness.siren(Fixture.siren([pokrovska, raion]), etag: "\"b\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "353" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(11)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)

    await harness.pass(11)
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix(AirAlertsFeature.startNotification) == true)

    await harness.pass(22)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    #expect(harness.posted.value.count == 2)
    #expect(store.state.alarms == 1 && store.state.endFlashes == 1)
    await store.send(.stop)
  }

  /// Luhansk oblast, 16, is under its own alert since November, and Svatove's hromada, 813, inside it, under one of a
  /// day: both end, the all clear. Svatove's comes back as Svatove raion, 85, declares a fresh one: alone on a part, it
  /// is background, so the start names the raion alone.
  @Test
  func aPartsDaysAlertBackBesideAFreshOneIsBackground() async {
    let harness = Harness()
    let oblast = ("16", "AIR", ["Red"] as [String]?, "2026-11-01T22:11:31Z")
    let svatove = ("813", "AIR", ["Yellow"] as [String]?, "2026-09-20T08:00:00Z")
    let raion = ("85", "AIR", ["Yellow"] as [String]?, "2026-12-02T10:16:20Z")
    harness.answer(
      Harness.alerts, Harness.siren(Fixture.siren([oblast, svatove])), Harness.siren(Harness.calm, etag: "\"c\""),
      Harness.siren(Fixture.siren([svatove, raion]), etag: "\"r\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = "16" }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(11)
    #expect(harness.posted.value.count == 1 && store.state.endFlashes == 1)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == .partial(.yellow))
    let raionName = Fixture.regions.regions["85"]?.shownName ?? "-"
    let partial = "\(AirAlertsFeature.startNotification) \(Region.Kind.oblast.partialAlert)"
    #expect(harness.posted.value.last == "\(partial) · \(AirLevel.yellow.name) · \(raionName)")
    await store.send(.stop)
  }

  /// A red level declared on Pokrovska's yellow alert of a day (353), then gone again, as siren.pp.ua dates each level
  /// apart: the red one starts, and once it is gone and nothing fresh is left, it has ended, so the all clear comes and
  /// the alarm ends. Dnipropetrovsk oblast, 9, reads calm around it, the hromada under its alert of a day. The cases
  /// run one after the other: they share the notch indicators.
  @Test(.serialized, arguments: [("9", AreaState.calm, AreaState.partial(.red)), ("353", .alert(.longRunning), .alert(.red))])
  func aRedLevelOnADaysYellowEndsWithTheAllClear(place: RegionID, around: AreaState, during: AreaState) async {
    let harness = Harness()
    let yellow = #"{"alertLevel": "Yellow", "createdAt": "2026-09-17T10:06:09Z"}"#
    let red = #"{"alertLevel": "Red", "createdAt": "2026-12-02T10:16:05Z"}"#
    func pokrovska(_ levels: String) -> Data {
      Data(#"[{"activeAlerts": [{"regionId": "353", "type": "AIR", "lastUpdate": "2026-12-02T10:16:05Z", "activeAlertLevels": [\#(levels)]}]}]"#.utf8)
    }
    harness.answer(
      Harness.alerts, Harness.siren(pokrovska(yellow)), Harness.siren(pokrovska(yellow + ", " + red), etag: "\"r\""),
      Harness.siren(pokrovska(yellow), etag: "\"y\"")
    )
    let store = harness.makeStore {
      watching(&$0)
      $0.$settings.withLock { $0.hromada = place }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaStatus?.air == around)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == during)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(harness.posted.value.first?.contains(AirLevel.red.name) == true)
    #expect(indicators[AirAlertsFeature.id]?.alarm == 1)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.red.colorValue)

    await harness.pass(11)
    #expect(store.state.hromadaStatus?.air == around)
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.last?.hasPrefix("\(AirAlertsFeature.endNotification) ") == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)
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
