import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's safety rule in a run: stale or missing data never reads as "no alert", and never ends one.
@MainActor
struct SafetyTests {
  @Test
  func snapshotAgeOver60sIsNeverLive() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning, age: 61), Harness.notModified(age: 70))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.reading == .delayed)
    // Poltava keeps its alert, as last known; Lviv has none in it, yet old data never says so.
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    let lviv = store.state.snapshot?.status(of: "845", in: Fixture.regions, reading: store.state.reading, at: store.state.now)
    #expect(lviv?.air == .unknown)
    await harness.pass(12)
    #expect(store.state.reading == .delayed)
    await store.send(.stop)
  }

  @Test
  func losingTheNetworkDuringAnAlertNeverEndsIt() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .offline)
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
      }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.reading == .live)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.yellow.colorValue)

    // A minute offline, Delayed: the alert as last known, with its time.
    await harness.pass(60)
    #expect(store.state.reading == .delayed)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing.isEmpty == false)
    #expect(indicators[AirAlertsFeature.id]?.trailing != [.text("?")])

    // Five minutes offline, No data: the alert stays in the notch, with a question mark. Nothing ends; a notification
    // says only that the data is gone.
    await harness.pass(240)
    #expect(store.state.reading == .noData)
    #expect(store.state.hromadaStatus?.air == .unknown)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.noDataNotification) == true)
    #expect(store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.yellow.colorValue)
    await store.send(.stop)
  }

  /// Freshness goes by age only: a failure 5 s after a good answer leaves it Live. At 31 s the data is late, and a calm
  /// hromada shows a grey question mark in the notch, never "no alert".
  @Test
  func aFailureLeavesLiveAndLateDataAsksInTheNotch() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), .failed)
    let store = harness.makeStore { $0.$settings.withLock { $0.showsInNotch = true } }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])

    await harness.pass(5)
    await store.send(.primaryAnswered(.failed))
    #expect(store.state.reading == .live)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])

    await harness.pass(26)
    #expect(store.state.reading == .delayed)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone")])
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
    #expect(indicators[AirAlertsFeature.id]?.tint == nil)
    await store.send(.stop)
  }

  /// siren.pp.ua tells its snapshot's age in every answer, 304s included (captured on 2026-12-02): an answer without it is
  /// never good, so a feed that stops telling it is never Live and ends in No data.
  @Test
  func anAnswerWithoutSnapshotAgeIsNeverLive() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .answer(InternetResponse(status: 304)))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.reading == .live)
    await harness.pass(31)
    #expect(store.state.reading == .delayed)
    await harness.pass(150)
    #expect(store.state.reading == .noData)
    await store.send(.stop)

    // A full answer without it shows nothing.
    let other = Harness()
    other.answer(Harness.alerts, .answer(InternetResponse(status: 200, headers: ["ETag": "\"a\""], body: Harness.morning)))
    let next = other.makeStore()
    await next.send(.start)
    await next.receive(\.primaryAnswered)
    #expect(next.state.snapshot == nil)
    #expect(next.state.reading == .noData)
    await next.send(.stop)
  }

  /// The nginx in front of siren.pp.ua serves its cached answer marked `X-Cache-Status: STALE` when siren.pp.ua fails,
  /// with the snapshot age it had then: such an answer is never good, so a feed served stale ends in No data.
  @Test
  func anAnswerServedStaleIsNeverGood() async {
    let harness = Harness()
    let stale = ["ETag": "\"a\"", "X-Snapshot-Age": "1", "X-Cache-Status": "STALE"]
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .answer(InternetResponse(status: 304, headers: stale)))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.reading == .live)
    await harness.pass(31)
    #expect(store.state.reading == .delayed)
    await harness.pass(150)
    #expect(store.state.reading == .noData)
    await store.send(.stop)

    // A full answer served stale shows nothing.
    let other = Harness()
    other.answer(Harness.alerts, .answer(InternetResponse(status: 200, headers: stale, body: Harness.morning)))
    let next = other.makeStore()
    await next.send(.start)
    await next.receive(\.primaryAnswered)
    #expect(next.state.snapshot == nil)
    #expect(next.state.reading == .noData)
    await next.send(.stop)
  }

  /// Live with Poltava raion's alert, from a snapshot 2 s old; then a calm answer from a snapshot 90 s old, taken before
  /// the one shown. It never replaces it and counts as a failure: the alert stays, the data only ages, and siren.pp.ua is
  /// asked again after a doubled wait. "Updated … ago" counts from when the data shown was taken: its receipt less its
  /// snapshot's age.
  @Test
  func aSnapshotOlderThanTheOneShownNeverReplacesIt() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning, age: 2), Harness.siren(Harness.calm, etag: "\"b\"", age: 90))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.updatedAt == Harness.start.addingTimeInterval(-2))

    await harness.pass(11)
    #expect(store.state.snapshot == Fixture.siren)
    #expect(store.state.reading == .live)
    #expect(store.state.hromadaStatus?.air == .alert(.yellow))
    #expect(store.state.updatedAt == Harness.start.addingTimeInterval(-2))
    await harness.pass(20)
    #expect(harness.times(Harness.alerts) == [0, 11, 31])
    await store.send(.stop)
  }

  /// siren.pp.ua lags: its snapshot with the alert is 55 s old, still live; the next, calm, is 61 s old, late. The alert
  /// is Poltava raion's, or Crimea's since 2022, whose end is the all clear too, as the status shows it. The cases run
  /// one after the other: they share the notch indicators.
  @Test(.serialized, arguments: [false, true])
  func endIsPostedOnlyFromALiveSnapshot(crimea: Bool) async {
    let harness = Harness()
    let alert = crimea ? Fixture.siren([("9999", "AIR", ["Red"], "2022-12-10T22:22:00Z")]) : Harness.morning
    harness.answer(
      Harness.alerts,
      Harness.siren(alert, age: 55),
      Harness.siren(Harness.calm, etag: "\"b\"", age: 61),
      Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
        if crimea { $0.hromada = "9999" }
      }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    // A calm answer whose data is a minute old ends nothing: the alert stays in the notch.
    await harness.pass(11)
    #expect(store.state.reading == .delayed)
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.tint == (crimea ? AirLevel.longRunning : .yellow).colorValue)

    // A live calm answer does: the notification, and one green flash.
    await harness.pass(11)
    #expect(store.state.reading == .live)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.endNotification) == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirAlertsFeature.allClear)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])
    await store.send(.stop)
  }

  /// The first answer only tells what is seen; a new alert after it alarms the notch and notifies, with its level.
  @Test
  func aNewAlertOverTheHromadaAlarmsAndNotifies() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), Harness.siren(Harness.morning, etag: "\"b\""))
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
      }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(harness.posted.value.isEmpty)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)

    await harness.pass(11)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(indicators[AirAlertsFeature.id]?.alarm == store.state.alarms)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.yellow.colorValue)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    await store.send(.stop)
  }
}
