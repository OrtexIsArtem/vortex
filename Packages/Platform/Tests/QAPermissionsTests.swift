#if DEBUG
  import Foundation
  import Testing
  import VortexCore

  @testable import VortexPlatform

  /// The `perm` command on the simulated macOS of a QA run.
  @MainActor
  struct QAPermissionsTests {
    @Test
    func permSetsAnswersTogglesAndFlagsAsMacOSWould() throws {
      let simulated = SimulatedPermissions()
      try QAPermissions.apply(["set": "accessibility:granted,notifications:denied"], to: simulated)
      #expect(simulated.statuses[.accessibility] == .granted)
      #expect(simulated.statuses[.notifications] == .notGranted)
      try QAPermissions.apply(["answer": "screenRecording:allow", "toggle": "accessibility:off"], to: simulated)
      #expect(simulated.state.answers[.screenRecording] == .allow)
      #expect(simulated.statuses[.accessibility] == .notGranted)
      try QAPermissions.apply(["pasteboardAsks": "true", "liveScreenRecording": "true"], to: simulated)
      #expect(simulated.state.pasteboardAsks)
      #expect(simulated.state.liveScreenRecording)
      // Only `perm`: no prompt, no pane.
      #expect(simulated.state.events.isEmpty)
    }

    @Test
    func aBadArgumentChangesNothing() {
      let simulated = SimulatedPermissions()
      #expect(throws: QAError.self) { try QAPermissions.apply(["set": "accessibility:granted,camera:granted"], to: simulated) }
      #expect(throws: QAError.self) { try QAPermissions.apply(["set": "accessibility:on"], to: simulated) }
      #expect(throws: QAError.self) { try QAPermissions.apply(["answer": "accessibility:maybe"], to: simulated) }
      #expect(throws: QAError.self) { try QAPermissions.apply(["toggle": "accessibility:yes"], to: simulated) }
      #expect(throws: QAError.self) { try QAPermissions.apply(["pasteboardAsks": "1"], to: simulated) }
      #expect(throws: QAError.self) { try QAPermissions.apply(["set": "accessibility:granted", "volume": "11"], to: simulated) }
      #expect(simulated.state.settings.isEmpty)
    }

    /// The state is saved and read back as after a relaunch: a grant that waited for one now works.
    @Test
    func aSavedStateStartsAsAfterARelaunch() throws {
      let simulated = SimulatedPermissions()
      simulated.request(.screenRecording)
      simulated.toggle(.screenRecording, on: true)
      #expect(simulated.statuses[.screenRecording] == .grantedAfterRestart)
      let data = try JSONEncoder().encode(simulated.state)
      let restored = SimulatedPermissions(try JSONDecoder().decode(SimulatedPermissions.State.self, from: data))
      restored.relaunch()
      #expect(restored.statuses[.screenRecording] == .granted)
    }
  }
#endif
