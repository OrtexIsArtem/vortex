import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's news, by presence and never by duration: a start when an air alert comes to cover the hromada, an end when
/// none covers it any more, from live data only. A day passing, a source's new start time and a switch of source are no
/// news.
@MainActor
struct NewsTests {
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

  /// The notch and notifications on.
  private func watching(_ state: inout AirAlertsFeature.State) {
    state.$settings.withLock {
      $0.showsInNotch = true
      $0.notifies = true
    }
  }
}
