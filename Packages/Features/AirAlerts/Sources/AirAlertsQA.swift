#if DEBUG
  import AppKit
  import ComposableArchitecture
  import SwiftUI
  import VortexCore
  import VortexPlatform

  extension AirAlertsModule {
    private static var isRegistered = false
    /// The `airalerts` and `airalerts-settings` windows, made at their first snapshot.
    private static var windows: [String: NSWindow] = [:]

    /// QA mode's `airalerts` command, which stands for the person in the tab and the settings:
    /// - `hromada id=<region id>` chooses the hromada (`1060` is Poltava's);
    /// - `notch=on|off` and `notify=on|off` flip the switches; `force=on|off` the debug switch "Use alerts.in.ua";
    /// - `token=<value>` saves an alerts.in.ua token, as the settings' field does; `token=` with nothing removes it;
    /// - `press=turnOn|restart` presses the Notifications row in the settings.
    /// The state section `airalerts` has the source in use, the freshness, the hromada's status, the request count, the
    /// token's state and whether anything shows the alerts. The windows `airalerts` (the tab) and `airalerts-settings`
    /// draw them, off every display, as a closed window does: kept for the next snapshot, they never count as on
    /// screen.
    static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "airalerts") { QAState(store.state) }
      QA.registerWindow(id: "airalerts") {
        qaWindow("airalerts", width: VortexMetrics.windowSize.width - VortexMetrics.sidebarWidth, height: VortexMetrics.windowSize.height) {
          AirAlertsView(store: store)
        }
      }
      QA.registerWindow(id: "airalerts-settings") {
        // The window's width less the sidebar and the paddings of the settings' scroll view (SettingsView).
        qaWindow("airalerts-settings", width: VortexMetrics.windowSize.width - VortexMetrics.sidebarWidth - 10 - 18, height: nil) {
          AirAlertsSettingsView(store: store).padding(.vertical, 6)
        }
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
        guard arguments.keys.contains(where: ["hromada", "notch", "notify", "force", "token"].contains) else {
          throw QAError("airalerts takes hromada id=, notch=on|off, notify=on|off, force=on|off, token=<value>, press=turnOn|restart")
        }
        if arguments["hromada"] != nil {
          guard let id = arguments["id"], store.regions?.regions[id] != nil else { throw QAError("hromada takes id=<a region id>") }
          store.send(.hromadaChosen(id))
        }
        let switches: [(String, (Bool) -> AirAlertsFeature.Action)] = [
          ("notch", AirAlertsFeature.Action.notchSwitched),
          ("notify", AirAlertsFeature.Action.notificationsSwitched),
          ("force", AirAlertsFeature.Action.forceFallbackSwitched),
        ]
        for (name, action) in switches {
          guard let value = arguments[name] else { continue }
          guard ["on", "off"].contains(value) else { throw QAError("\(name)= takes on or off") }
          store.send(action(value == "on"))
        }
        if let token = arguments["token"] {
          store.send(token.isEmpty ? .tokenRemoveTapped : .tokenSaveTapped(token))
        }
      }
    }

    /// Air Alerts in the state dump, as plain words.
    struct QAState: Encodable {
      var isRunning: Bool
      /// siren.pp.ua or alerts.in.ua.
      var source: String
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
      /// The tab says so 30 s on, adding `outage`: fallbackServes, fallbackUnavailable, addToken or alone.
      var silentSince: Double?
      var outage: String
      var requests: Int
      /// none, saved, unreadable or refused; never the token itself.
      var token: String
      var forcesFallback: Bool
      var showsInNotch: Bool
      var notifies: Bool
      /// A view on screen, the notch or notifications show the alerts: the sources are asked only then.
      var isShown: Bool

      @MainActor
      init(_ state: AirAlertsFeature.State) {
        isRunning = state.isRunning
        source = state.source == .primary ? "siren.pp.ua" : "alerts.in.ua"
        reading = "\(state.reading)"
        hromada = state.hromada?.name
        status = state.hromadaStatus.map { "\($0.air)" + ($0.others.isEmpty ? "" : " · \($0.others)") }
        since = state.hromadaStatus?.since.map(QA.time(of:))
        alerts = state.snapshot?.alerts.count
        updatedAt = state.updatedAt.map(QA.time(of:))
        silentSince = state.primaryIsSilent ? state.primaryHeardAt.map(QA.time(of:)) : nil
        outage = "\(state.outage)"
        requests = state.requests
        token = state.tokenProblem.map { "\($0)" } ?? (state.token == nil ? "none" : "saved")
        forcesFallback = state.forcesFallback
        showsInNotch = state.settings.showsInNotch
        notifies = state.settings.notifies
        isShown = state.isShown
      }
    }

    /// A view with the live store, drawn off every display at its size; without a height, as tall as it is now.
    private static func qaWindow(_ id: String, width: CGFloat, height: CGFloat?, content: () -> some View) -> NSWindow {
      let window = windows[id] ?? {
        let view = content()
          .frame(width: width, height: height)
          .font(.system(size: 13))
          .foregroundStyle(VortexColor.primaryText)
          .toggleStyle(.vortex)
          .background(VortexColor.windowBackground)
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        windows[id] = window
        return window
      }()
      let size = window.contentView?.fittingSize ?? .zero
      window.setFrame(QA.offscreen(CGRect(origin: .zero, size: size)), display: false)
      return window
    }
  }
#endif
