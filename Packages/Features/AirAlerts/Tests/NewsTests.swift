import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's news, never by duration: a start when a region over the hromada newly carries an air alert or the level
/// over it rises from yellow to red, from live or late data; an end when none covers it any more, from live data only.
/// A day passing, a source's new start time and a switch of source are no news.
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

  /// Live and calm; then an answer whose snapshot is 90 s old lists a red alert over the hromada. Late data may start
  /// an alert: it is posted once, and the notch shows it in red with its time, never "?". Late data never ends it.
  @Test
  func aStartSeenInLateDataIsNews() async {
    let harness = Harness()
    let red = Fixture.siren([("109", "AIR", ["Red"], "2026-12-02T10:16:00Z")])
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), Harness.siren(red, etag: "\"r\"", age: 90))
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

  /// siren.pp.ua bumps the lastUpdate of Luhansk oblast's alert of a month, so it reads fresh, then it reads a month old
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

  /// The sources date one alert differently: siren.pp.ua from its last update, 20 h ago, alerts.in.ua from its start, 25 h
  /// ago. alerts.in.ua stands in, and answers twice: the alert never stopped, so nothing is posted.
  @Test
  func aSwitchOfStartTimesIsNoNews() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    let siren = Fixture.siren([("109", "AIR", ["Yellow"], "2026-12-01T14:16:00Z")])
    harness.answer(Harness.alerts, Harness.siren(siren), .failed)
    let active = Data(#"{"alerts": [{"location_uid": "109", "alert_type": "air_raid", "alert_level": "yellow", "started_at": "2026-12-01T09:16:00.000Z"}]}"#.utf8)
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
