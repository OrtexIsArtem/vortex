import Testing
import VortexPlatform

@testable import FeatureAirAlerts

/// QA mode's `airalerts` command, which stands for the person in the tab and the settings.
@MainActor
struct AirAlertsQATests {
  /// Every argument is checked before any is sent: a bad one never goes unchecked, nor a good one beside it alone.
  @Test
  func nothingIsSentBeforeEveryArgumentIsChecked() throws {
    func actions(_ arguments: [String: String]) throws -> [AirAlertsFeature.Action] {
      try AirAlertsModule.qaActions(arguments, regions: Fixture.regions)
    }
    #expect(throws: QAError.self) { try actions(["notify": "on", "notch": "maybe"]) }
    #expect(throws: QAError.self) { try actions(["press": "turnOn", "notch": "on"]) }
    #expect(try actions(["area": "", "id": "1060", "notch": "on"]) == [.areaChosen("1060"), .notchToggled(true)])
    #expect(throws: QAError.self) { try actions(["area": "", "id": "nowhere", "notch": "on"]) }
  }
}
