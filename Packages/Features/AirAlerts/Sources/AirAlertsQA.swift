#if DEBUG
  import ComposableArchitecture
  import SwiftUI
  import VortexCore
  import VortexPlatform

  extension AirAlertsModule {
    private static var isRegistered = false

    /// QA mode's `airalerts` command, which stands for the person in the tab and the settings:
    /// - `area id=<region id>` chooses the area: a hromada (`1060` is Poltava's), a raion (`109`) or an oblast (`19`);
    /// - `query=<text>` types into the picker's search, which the window `airalerts-picker` draws as its popover does;
    /// - `notch=on|off`, `notify=on|off` and `cities=on|off` flip the switches;
    /// - `press=turnOn|restart`, alone, presses the Notifications row in the settings.
    /// The state section `airalerts` has the freshness, the area's status, whether siren.pp.ua is silent and whether
    /// anything shows the alerts; the requests are in the system events log. The windows `airalerts` (the tab)
    /// and `airalerts-settings` draw them, off every display, as a closed window does: kept for the next snapshot, they
    /// never count as on screen.
    static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "airalerts") { QAState(store.state) }
      QA.registerSnapshotWindow(id: "airalerts") {
        AirAlertsView(store: store)
          .frame(width: VortexMetrics.windowSize.width - VortexMetrics.sidebarWidth, height: VortexMetrics.windowSize.height)
      }
      QA.registerSnapshotWindow(id: "airalerts-settings") {
        // The window's width less the sidebar and the paddings of the settings' scroll view (SettingsView).
        AirAlertsSettingsView(store: store)
          .frame(width: VortexMetrics.windowSize.width - VortexMetrics.sidebarWidth - 10 - 18)
          .padding(.vertical, 6)
      }
      QA.registerSnapshotWindow(id: "airalerts-picker") {
        PlacePicker(store: store) {}
      }
      QA.register(command: "airalerts") { arguments in
        for action in try qaActions(arguments, regions: store.regions, statuses: store.permissionStatuses) {
          store.send(action)
        }
      }
    }

    /// What an `airalerts` command sends, in order. Every argument is checked before any is sent, so a refused command
    /// changes nothing: `press=`, a click on one row, goes alone, as beside it another argument would go unchecked or
    /// unsent. `showing`: Settings › Features shows, where the Notifications row is.
    @MainActor
    static func qaActions(
      _ arguments: [String: String],
      regions: RegionTree?,
      statuses: [Permission: PermissionStatus],
      showing: Bool = QA.isShowing(.featureSettings)
    ) throws -> [AirAlertsFeature.Action] {
      let usage = "airalerts takes area id=, query=<text>, notch=on|off, notify=on|off, cities=on|off, or press=turnOn|restart alone"
      if arguments["press"] != nil {
        guard arguments.keys.allSatisfy(["press", "permission"].contains) else { throw QAError(usage) }
        var pressed: [AirAlertsFeature.Action] = []
        let pressedRow = try QAPermissions.pressRow(
          arguments,
          needs: permissionNeeds,
          statuses: statuses,
          showing: showing,
          turnOn: { pressed.append(.turnOnTapped($0)) },
          restart: { pressed.append(.restartTapped) }
        )
        guard pressedRow else { throw QAError(usage) }
        return pressed
      }
      let actions = ["area", "query", "notch", "notify", "cities"]
      guard arguments.keys.contains(where: actions.contains),
            arguments.keys.allSatisfy((actions + ["id"]).contains)
      else { throw QAError(usage) }
      let area: RegionID? = arguments["area"] == nil ? nil : arguments["id"] ?? ""
      if let area, regions?.regions[area] == nil { throw QAError("area takes id=<a region id>") }
      let notch = try QA.onOff("notch", in: arguments)
      let notify = try QA.onOff("notify", in: arguments)
      let cities = try QA.onOff("cities", in: arguments)
      return [
        area.map { .areaChosen($0) },
        arguments["query"].map { .queryChanged($0) },
        notch.map { .notchToggled($0) },
        notify.map { .notificationsToggled($0) },
        cities.map { .cityNamesToggled($0) },
      ].compactMap { $0 }
    }

    /// Air Alerts in the state dump, as plain words.
    struct QAState: Encodable {
      var isEnabled: Bool
      /// live, delayed or noData.
      var reading: String
      var area: String?
      /// calm, alert(level), unknown; the level, the badges.
      var status: String?
      var since: Double?
      var alerts: Int?
      /// When the data shown was taken, in seconds since the run started.
      var updatedAt: Double?
      /// Since when siren.pp.ua isn't answering, in seconds since the run started; nil while its last answer was good.
      /// The tab says so 30 s on, or "No internet" instead, `isOffline`, when its last request found no connection.
      var silentSince: Double?
      var isOffline: Bool
      var showsInNotch: Bool
      var notifies: Bool
      var showsCityNames: Bool
      /// A view on screen, the notch or notifications show the alerts: siren.pp.ua is asked only then.
      var isShown: Bool

      @MainActor
      init(_ state: AirAlertsFeature.State) {
        isEnabled = state.isEnabled
        reading = "\(state.reading)"
        area = state.area?.name
        status = state.areaStatus.map { "\($0.air)" + ($0.others.isEmpty ? "" : " · \($0.others)") }
        since = state.areaStatus?.since.map(QA.time(of:))
        alerts = state.snapshot?.alerts.count
        updatedAt = state.updatedAt.map(QA.time(of:))
        silentSince = state.isSilent ? state.heardAt.map(QA.time(of:)) : nil
        isOffline = state.isOffline
        showsInNotch = state.settings.showsInNotch
        notifies = state.settings.notifies
        showsCityNames = state.settings.showsCityNames
        isShown = state.isShown
      }
    }
  }
#endif
