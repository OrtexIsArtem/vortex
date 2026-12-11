import Foundation
import IOKit.ps
import Testing

@testable import VortexPlatform

/// The battery as the power sources describe it.
struct BatteryTests {
  /// The internal battery's level comes from its capacity now and at most, and it powers the Mac while its state says
  /// battery power.
  @Test
  func theInternalBatteryGivesItsLevelAndWhetherItPowersTheMac() {
    let ups: [String: Any] = [kIOPSTypeKey: kIOPSUPSType, kIOPSCurrentCapacityKey: 50, kIOPSMaxCapacityKey: 100]
    let battery: [String: Any] = [
      kIOPSTypeKey: kIOPSInternalBatteryType,
      kIOPSCurrentCapacityKey: 14,
      kIOPSMaxCapacityKey: 100,
      kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue,
    ]
    #expect(PowerSources.battery(in: [ups, battery]) == Battery(level: 14, isOnBattery: true))
    var charging = battery
    charging[kIOPSPowerSourceStateKey] = kIOPSACPowerValue
    charging[kIOPSCurrentCapacityKey] = 2_150
    charging[kIOPSMaxCapacityKey] = 4_300
    #expect(PowerSources.battery(in: [charging]) == Battery(level: 50, isOnBattery: false))
  }

  /// A Mac without a battery, or one whose battery says nothing of its capacity, has none.
  @Test
  func withoutAnInternalBatteryThereIsNone() {
    #expect(PowerSources.battery(in: []) == nil)
    #expect(PowerSources.battery(in: [[kIOPSTypeKey: kIOPSUPSType, kIOPSCurrentCapacityKey: 5, kIOPSMaxCapacityKey: 100]]) == nil)
    #expect(PowerSources.battery(in: [[kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSMaxCapacityKey: 0]]) == nil)
  }
}

#if DEBUG
  /// In the simulated clients' suite, which changes the simulation one test at a time.
  extension QAClientsTests {
    /// In a QA run the battery, the lid and the heat come only from `sim set`, at once and at each change; the
    /// assertion is only logged.
    @Test
    @MainActor
    func theBatteryTheLidAndTheHeatFollowSimSet() async throws {
      defer {
        QASimulation.update {
          let defaults = QASimulation()
          $0.batteryLevel = defaults.batteryLevel
          $0.onBattery = defaults.onBattery
          $0.lidClosed = defaults.lidClosed
          $0.overheating = defaults.overheating
        }
      }
      try QASimulation.update { try $0.set(["batteryLevel": "40", "onBattery": "false", "lidClosed": "false"]) }
      let power = PowerClient.qa
      var batteries = power.battery().makeAsyncIterator()
      var lids = power.lidClosed().makeAsyncIterator()
      var heat = power.isOverheating().makeAsyncIterator()
      #expect(await batteries.next() == Battery(level: 40, isOnBattery: false))
      #expect(await lids.next() == false)
      #expect(await heat.next() == false)
      _ = try QASystem.shared.simulate(["set": "", "batteryLevel": "14", "onBattery": "true"])
      #expect(await batteries.next() == Battery(level: 14, isOnBattery: true))
      _ = try QASystem.shared.simulate(["set": "", "lidClosed": "true", "overheating": "true"])
      #expect(await lids.next() == true)
      #expect(await heat.next() == true)
      await power.preventIdleSleep(true)
      #expect(QALog.events.value.last { $0.client == "power" }?.detail["on"] == "true")
    }

    @Test
    func aBadPowerValueChangesNothing() {
      var simulation = QASimulation()
      #expect(throws: QAError.self) { try simulation.set(["batteryLevel": "101"]) }
      #expect(throws: QAError.self) { try simulation.set(["adminPrompt": "maybe"]) }
      #expect(simulation == QASimulation())
    }
  }
#endif
