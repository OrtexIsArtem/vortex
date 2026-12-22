import Testing

@testable import VortexPlatform

struct InputActivityClientTests {
  /// A key is input too, so any input is never older than the last key. The key is read first: one pressed in between
  /// only makes the input newer, and a second more is allowed for the time between the two reads.
  @Test
  func anyInputIsAtLeastAsRecentAsTheLastKey() {
    let activity = InputActivityClient.liveValue
    let key = activity.sinceLastKey()
    let input = activity.sinceLastInput()
    #expect(key >= .zero && input >= .zero)
    #expect(input <= key + .seconds(1))
  }
}

#if DEBUG
  /// In the simulated clients' suite, which changes the simulation one test at a time.
  extension QAClientsTests {
    /// In a QA run what the person does comes only from `sim set`: at the Mac and typing nothing unless it says so.
    @Test
    func whatThePersonDoesFollowsSimSet() throws {
      defer {
        QASimulation.update {
          let defaults = QASimulation()
          $0.typing = defaults.typing
          $0.away = defaults.away
          $0.mouseDown = defaults.mouseDown
        }
      }
      let activity = InputActivityClient.qa
      #expect(activity.sinceLastInput() == .zero)
      #expect(activity.sinceLastKey() > .seconds(60))
      #expect(!activity.isMouseButtonDown())
      try QASimulation.update { try $0.set(["typing": "true", "away": "90", "mouseDown": "true"]) }
      #expect(activity.sinceLastKey() == .zero)
      #expect(activity.sinceLastInput() == .seconds(90))
      #expect(activity.isMouseButtonDown())
      var simulation = QASimulation()
      #expect(throws: QAError.self) { try simulation.set(["away": "-1"]) }
    }
  }
#endif
