import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// QA mode's `airalerts` command, which stands for the person in the tab and the settings.
@MainActor
struct AirAlertsQATests {
  /// `press=` is a click on the Notifications row, alone: beside another argument it is refused before it presses, so a
  /// bad argument never goes unchecked, nor a good one unsent. Every other argument is checked before any is sent.
  @Test
  func pressGoesAloneAndNothingIsSentBeforeEveryArgumentIsChecked() throws {
    func actions(_ arguments: [String: String], showing: Bool = true) throws -> [AirAlertsFeature.Action] {
      try AirAlertsModule.qaActions(
        arguments, regions: Fixture.regions, statuses: [.notifications: .notGranted], showing: showing
      )
    }
    #expect(try actions(["press": "turnOn"]) == [.turnOnTapped(.notifications)])
    #expect(throws: QAError.self) { try actions(["press": "turnOn"], showing: false) }
    #expect(throws: QAError.self) { try actions(["press": "turnOn", "notch": "maybe"]) }
    #expect(throws: QAError.self) { try actions(["press": "turnOn", "notch": "on"]) }
    #expect(throws: QAError.self) { try actions(["press": "sideways"]) }
    #expect(try actions(["area": "", "id": "1060", "notch": "on"]) == [.areaChosen("1060"), .notchToggled(true)])
    #expect(throws: QAError.self) { try actions(["area": "", "id": "nowhere", "notch": "on"]) }
  }
}
