#if DEBUG
  import ComposableArchitecture
  import Testing
  import VortexCore
  import VortexPlatform

  @testable import VortexShell

  /// The marks QA's state lists per feature, control, sidebar dot and settings rows, and the press of such a row.
  struct PermissionsQATests {
    static let home = FeatureDescriptor(id: "home", title: "Home", symbol: "house")
    static let tasks = FeatureDescriptor(
      id: "tasks", title: "Tasks", symbol: "checklist",
      permissionNeeds: [PermissionNeed(.screenRecording, reason: "Turns a screenshot into a new task.")]
    )
    static let timer = FeatureDescriptor(
      id: "timer", title: "Timer", symbol: "timer",
      permissionNeeds: [PermissionNeed(.notifications, reason: "Tells you when a timer ends.")]
    )

    @Test
    func everythingSkippedMarksOnlyWhereEachFeatureShowsItsPermissions() {
      let statuses: [Permission: PermissionStatus] = [
        .notifications: .notGranted, .accessibility: .notGranted, .screenRecording: .notGranted, .pasteboard: .notNeeded,
      ]
      // Home has no control of its own that needs a permission: keyboard cleaning's button is in the dock.
      let home = PermissionsQA.marks(of: Self.home, statuses)
      #expect(home.control == nil)
      #expect(home.sidebar == nil)
      #expect(home.settings.isEmpty)
      let tasks = PermissionsQA.marks(of: Self.tasks, statuses)
      #expect(tasks.control == .warning)
      #expect(tasks.sidebar == .screenRecording)
      #expect(tasks.settings == [.screenRecording: .warning])
      let timer = PermissionsQA.marks(of: Self.timer, statuses)
      #expect(timer.control == nil)
      #expect(timer.sidebar == .notifications)
      #expect(timer.settings == [.notifications: .warning])
    }

    /// A press needs its control on screen: the window open on the tab or on a feature's page in Settings › Features,
    /// and not under a utility's cover, as keyboard cleaning's lock screen.
    @Test
    func aControlShowsOnlyInTheOpenWindowAndNeverUnderACover() {
      @Shared(.windowCover) var cover
      defer { $cover.withLock { $0 = nil } }
      var state = ShellFeature.State(features: [Self.home, Self.tasks, Self.timer])
      state.selectedTab = .feature("tasks")
      #expect(!PermissionsQA.isShowing(.tab("tasks"), in: state))
      state.openReason = .click
      #expect(PermissionsQA.isShowing(.tab("tasks"), in: state))
      #expect(!PermissionsQA.isShowing(.tab("timer"), in: state))
      #expect(!PermissionsQA.isShowing(.featureSettings, in: state))
      $cover.withLock { $0 = WindowCover(feature: "keyboard", holdsKeyboard: true) }
      #expect(!PermissionsQA.isShowing(.tab("tasks"), in: state))
      $cover.withLock { $0 = nil }
      state.selectedTab = .settings
      state.settingsSection = .general
      #expect(!PermissionsQA.isShowing(.featureSettings, in: state))
      state.settingsSection = .features
      // The list shows no feature's rows; a feature's page does.
      #expect(!PermissionsQA.isShowing(.featureSettings, in: state))
      state.settingsFeature = "timer"
      #expect(PermissionsQA.isShowing(.featureSettings, in: state))
      state.settingsSection = .activation
      #expect(!PermissionsQA.isShowing(.featureSettings, in: state))
      state.settingsSection = .features
      $cover.withLock { $0 = WindowCover(feature: "keyboard", holdsKeyboard: true) }
      #expect(!PermissionsQA.isShowing(.featureSettings, in: state))
    }

    /// `perm press=` presses a row of the feature whose page shows, and only a button that is there.
    @Test
    @MainActor
    func aRowIsPressedOnlyWhileItShowsThatButton() async throws {
      let pressed = LockIsolated<[String]>([])
      @Shared(.permissionStatuses) var statuses
      func press(_ button: String, on page: FeatureID?, _ status: PermissionStatus?) async throws -> [String] {
        $statuses.withLock { $0 = status.map { [.notifications: $0] } ?? [:] }
        pressed.setValue([])
        var state = ShellFeature.State(features: [Self.home, Self.tasks, Self.timer])
        state.openReason = .click
        state.selectedTab = .settings
        state.settingsSection = .features
        state.settingsFeature = page
        try await withDependencies {
          $0.permissionPage.open = { permission in pressed.withValue { $0.append("page \(permission)") } }
          $0.systemClient.relaunch = { pressed.withValue { $0.append("relaunch") } }
        } operation: {
          try await PermissionsQA.pressRow(button, store: Store(initialState: state) { EmptyReducer() })
        }
        return pressed.value
      }
      #expect(try await press("turnOn", on: "timer", .notGranted) == ["page notifications"])
      #expect(try await press("restart", on: "timer", .grantedAfterRestart) == ["relaunch"])
      for (button, page, status) in [
        ("turnOn", "timer", .granted), ("turnOn", "timer", nil), ("turnOn", "timer", .grantedAfterRestart),
        ("restart", "timer", .notGranted), ("sideways", "timer", .notGranted),
        // Another feature's page, and the list.
        ("turnOn", "tasks", .notGranted), ("turnOn", nil, .notGranted),
      ] as [(String, FeatureID?, PermissionStatus?)] {
        await #expect(throws: QAError.self) { try await press(button, on: page, status) }
        #expect(pressed.value.isEmpty)
      }
    }

    /// A feature without a tab has no sidebar icon to put a dot on; its settings rows mark the permission all the same.
    @Test
    func aFeatureWithoutATabMarksOnlyItsSettingsRows() {
      let screenText = FeatureDescriptor(
        id: "screentext", title: "Screen Text", symbol: "text.viewfinder", kind: .utility,
        permissionNeeds: [PermissionNeed(.screenRecording, reason: "Reads the text in a frame you draw.")]
      )
      let marks = PermissionsQA.marks(of: screenText, [.screenRecording: .notGranted])
      #expect(marks == PermissionsQA.Marks(control: nil, sidebar: nil, settings: [.screenRecording: .warning]))
    }

    @Test
    func noMarksBeforeTheFirstReadAndNoYellowForRestart() {
      #expect(PermissionsQA.marks(of: Self.tasks, [:]) == PermissionsQA.Marks(control: nil, sidebar: nil, settings: [:]))
      let restart = PermissionsQA.marks(of: Self.tasks, [.screenRecording: .grantedAfterRestart])
      #expect(restart.control == nil)
      #expect(restart.sidebar == nil)
      #expect(restart.settings == [.screenRecording: .afterRestart])
    }
  }
#endif
