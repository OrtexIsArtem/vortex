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
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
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

    // Five minutes offline: Delayed, then No data; the alert stays in the notch, with a question mark.
    await harness.pass(300)
    #expect(store.state.reading == .noData)
    #expect(store.state.hromadaStatus?.air == .unknown)
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.yellow.colorValue)
    await store.send(.stop)
  }

  @Test
  func endIsPostedOnlyFromALiveSnapshot() async {
    let harness = Harness()
    harness.answer(
      Harness.alerts,
      Harness.siren(Harness.morning),
      Harness.siren(Harness.calm, etag: "\"b\"", age: 61),
      Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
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
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.yellow.colorValue)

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
