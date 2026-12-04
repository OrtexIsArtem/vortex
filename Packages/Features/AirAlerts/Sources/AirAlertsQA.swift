#if DEBUG
  import ComposableArchitecture
  import SwiftUI
  import VortexCore
  import VortexPlatform

  extension AirAlertsModule {
    private static var isRegistered = false

    /// QA mode's `airalerts` command, which stands for the person in the tab and the settings:
    /// - `hromada id=<region id>` chooses the place: a hromada (`1060` is Poltava's), a raion (`109`) or an oblast (`19`);
    /// - `query=<text>` types into the picker's search, which the window `airalerts-picker` draws as its popover does;
    /// - `notch=on|off`, `notify=on|off` and `cities=on|off` flip the switches;
    /// - `zoom=<1-6>` zooms the tab's map, as a pinch at the middle of the person's oblast would (the map's middle
    ///   without one); `zoom=1` is the whole map;
    /// - `press=turnOn|restart` presses the Notifications row in the settings.
    /// The state section `airalerts` has the freshness, the hromada's status, whether siren.pp.ua is silent and whether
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
        let pressedRow = try QAPermissions.pressRow(
          arguments,
          needs: permissionNeeds,
          statuses: store.permissionStatuses,
          turnOn: { store.send(.turnOnTapped($0)) },
          restart: { store.send(.restartTapped) }
        )
        if pressedRow { return }
        let actions = ["hromada", "query", "notch", "notify", "cities", "zoom"]
        guard arguments.keys.contains(where: actions.contains),
              arguments.keys.allSatisfy((actions + ["id"]).contains)
        else {
          throw QAError("airalerts takes hromada id=, query=<text>, notch=on|off, notify=on|off, cities=on|off, zoom=<1-6>, press=turnOn|restart")
        }
        let zoom = try arguments["zoom"].map { text in
          guard let scale = Double(text), (1...Double(MapZoom.maxScale)).contains(scale) else {
            throw QAError("zoom takes a scale from 1 to 6")
          }
          return CGFloat(scale)
        }
        // Every argument is checked before any applies, so a refused command changes nothing.
        let hromada: RegionID? = arguments["hromada"] == nil ? nil : arguments["id"] ?? ""
        if let hromada, store.regions?.regions[hromada] == nil { throw QAError("hromada takes id=<a region id>") }
        let notch = try QA.onOff("notch", in: arguments)
        let notify = try QA.onOff("notify", in: arguments)
        let cities = try QA.onOff("cities", in: arguments)
        if let hromada { store.send(.hromadaChosen(hromada)) }
        if let query = arguments["query"] { store.send(.queryChanged(query)) }
        if let notch { store.send(.notchSwitched(notch)) }
        if let notify { store.send(.notificationsSwitched(notify)) }
        if let cities { store.send(.cityNamesSwitched(cities)) }
        if let zoom { QAMapZoom.shared.scale = zoom }
      }
    }

    /// Air Alerts in the state dump, as plain words.
    struct QAState: Encodable {
      var isRunning: Bool
      /// live, delayed or noData.
      var reading: String
      var hromada: String?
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
      /// A view on screen, the notch or notifications show the alerts: the sources are asked only then.
      var isShown: Bool

      @MainActor
      init(_ state: AirAlertsFeature.State) {
        isRunning = state.isRunning
        reading = "\(state.reading)"
        hromada = state.hromada?.name
        status = state.hromadaStatus.map { "\($0.air)" + ($0.others.isEmpty ? "" : " · \($0.others)") }
        since = state.hromadaStatus?.since.map(QA.time(of:))
        alerts = state.snapshot?.alerts.count
        updatedAt = state.updatedAt.map(QA.time(of:))
        silentSince = state.primaryIsSilent ? state.primaryHeardAt.map(QA.time(of:)) : nil
        isOffline = state.isOffline
        showsInNotch = state.settings.showsInNotch
        notifies = state.settings.notifies
        showsCityNames = state.settings.showsCityNames
        isShown = state.isShown
      }
    }
  }

  /// QA's way to the tab map's zoom, which is the view's own: `airalerts zoom=` sets the scale, and every tab map on
  /// screen or drawn for a snapshot takes it.
  @MainActor @Observable
  final class QAMapZoom {
    static let shared = QAMapZoom()
    var scale: CGFloat?
  }
#endif
