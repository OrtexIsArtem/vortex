#if DEBUG
  import ComposableArchitecture
  import Foundation
  import VortexCore
  import VortexPlatform

  /// The simulated macOS permissions in a QA run (VortexPlatform's `QAPermissions`): the `perm` command, the required
  /// set of this run, and the `permissions` section of the state with each feature's marks.
  @MainActor
  enum PermissionsQA {
    /// The required set of the run, kept in DataFolder/.qa/required.json so a relaunch keeps it.
    static var requiredFile: URL { DataFolder.url.appending(path: ".qa/required.json") }

    static func install(store: StoreOf<ShellFeature>) {
      if let data = try? Data(contentsOf: requiredFile),
         let required = try? JSONDecoder().decode(Set<Permission>.self, from: data) {
        store.send(.binding(.set(\.requiredPermissions, required)))
      }
      QA.isShowing = { place in isShowing(place, in: store.state) }
      QA.registerState(section: "permissions") { State(store: store) }
      QA.register(command: "perm") { arguments in
        if let button = arguments["press"], arguments.count == 1 {
          try await pressRow(button, store: store)
        } else {
          try perform(arguments, store: store)
        }
      }
    }

    /// Whether a place shows: the window is open on it, and no utility's cover, as keyboard cleaning's lock screen, which
    /// covers the tabs and takes no clicks through, is up.
    nonisolated static func isShowing(_ place: QA.Place, in state: ShellFeature.State) -> Bool {
      guard state.isOpen, state.windowCover == nil else { return false }
      switch place {
      case let .tab(id): return state.selectedTab == .feature(id)
      case .featureSettings:
        // Only a feature's own page in Settings › Features has its settings and their permission rows, not the list.
        return state.selectedTab == .settings && state.settingsSection == .features && state.settingsPage != nil
      }
    }

    /// `perm` as `QAPermissions.apply` takes it, plus `required=<p>,<p>|` (empty: none) and `quitReopen`, System
    /// Settings' own «Quit & Reopen»: the run relaunches and then sees what System Settings holds.
    static func perform(_ arguments: [String: String], store: StoreOf<ShellFeature>) throws {
      var required: Set<Permission>?
      if let text = arguments["required"] {
        let names = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let permissions = names.compactMap(Permission.init(rawValue:))
        guard permissions.count == names.count else {
          throw QAError("required= takes a comma list of \(Permission.allCases.map(\.rawValue).joined(separator: ", ")), or nothing")
        }
        required = Set(permissions)
      }
      try QAPermissions.apply(arguments)
      if let required {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try? encoder.encode(required.sorted { $0.rawValue < $1.rawValue }).write(to: requiredFile, options: .atomic)
        store.send(.binding(.set(\.requiredPermissions, required)))
      }
      if arguments["quitReopen"] != nil {
        QA.relaunch()
      }
    }

    /// `perm press=turnOn|restart`, alone: the button in a permission's row (`PermissionRows`) on the feature's page that
    /// shows in Settings › Features. Refused while no row there has it, as a user couldn't press it; an optional one's row
    /// shows only while its switch is on, which the shell doesn't know.
    static func pressRow(_ button: String, store: StoreOf<ShellFeature>) async throws {
      guard isShowing(.featureSettings, in: store.state), let page = store.settingsPage else {
        throw QAError("the rows are on a feature's page in Settings › Features, in the open window")
      }
      let rows = marks(of: page, store.permissionStatuses).settings
      if button == "turnOn", let off = rows.first(where: { $0.value == .warning }) {
        @Dependency(\.permissionPage) var permissionPage
        await permissionPage.open(off.key)
      } else if button == "restart", rows.values.contains(.afterRestart) {
        @Dependency(\.systemClient) var system
        await system.relaunch()
      } else {
        throw QAError("\(page.id)'s page has no row with that button now: press= takes turnOn or restart")
      }
    }

    /// Where a permission shows in a feature: the control (Tasks' «+»; a utility's dock button is in the `utilities`
    /// section), the sidebar dot, and the settings rows.
    struct Marks: Encodable, Equatable {
      /// `warning` or nil: only the controls in `controls` have one.
      var control: PermissionMark?
      /// The permission the dot names, or nil.
      var sidebar: Permission?
      /// One per permission that isn't working yet: `warning` ("Turn on") or `afterRestart` ("Restart Vortex").
      var settings: [Permission: PermissionMark]
    }

    /// The controls that show a yellow warning, by feature, with the permission each can't work without.
    nonisolated static let controls: [FeatureID: Permission] = ["tasks": .screenRecording]

    nonisolated static func marks(of feature: FeatureDescriptor, _ statuses: [Permission: PermissionStatus]) -> Marks {
      let control = controls[feature.id].flatMap { PermissionMark(statuses[$0]) == .warning ? PermissionMark.warning : nil }
      var settings: [Permission: PermissionMark] = [:]
      for need in feature.permissionNeeds {
        settings[need.permission] = PermissionMark(statuses[need.permission])
      }
      // A feature without a tab has no sidebar icon to put a dot on.
      let sidebar = feature.hasTab ? feature.permissionNeeds.firstOff(in: statuses) : nil
      return Marks(control: control, sidebar: sidebar, settings: settings)
    }

    struct State: Encodable {
      var required: [Permission]
      var blocked: Bool
      var appBlocked: Bool
      /// What the shell read; empty before the first read.
      var read: [Permission: PermissionStatus]
      var simulation: QAPermissions.Snapshot
      /// Running features only, by id, those without a tab too.
      var marks: [FeatureID: Marks]

      @MainActor init(store: StoreOf<ShellFeature>) {
        let statuses = store.permissionStatuses
        required = store.requiredPermissions.sorted { $0.rawValue < $1.rawValue }
        blocked = store.isBlocked
        appBlocked = store.appBlocked
        read = statuses
        simulation = QAPermissions.snapshot
        marks = Dictionary(uniqueKeysWithValues: store.runningFeatures.map { ($0.id, PermissionsQA.marks(of: $0, statuses)) })
      }
    }
  }
#endif
