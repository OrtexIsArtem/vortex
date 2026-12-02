#if DEBUG
  import AppKit
  import ComposableArchitecture
  import SwiftUI
  import VortexCore
  import VortexPlatform

  /// QA mode's time for the feature, set by `outages now=`: recorded schedules are shown on their own day.
  let qaNow = LockIsolated<Date?>(nil)

  extension OutagesModule {
    private static var isRegistered = false
    private static var windows: [String: NSWindow] = [:]

    /// QA mode's `outages` command, each argument as the person's or the clock's:
    /// - `region=<id>`, `operator=<id>`, `queue=<name>`, `day=today|tomorrow`: the menus and the day;
    /// - `notch=on|off`, `notify=on|off`: the switches of the two warnings, as the settings flip them;
    /// - `now=<ISO 8601>|clear`: the feature's time, as when the fixtures were recorded, then a tick;
    /// - `refresh`: a round now, against `sim internet`'s answers;
    /// - `press=turnOn|restart`: the notifications row on the settings page.
    /// The state section `outages` has the choice, the switches, the source in use, the days shown, the next change and
    /// the notch; the windows `outages` (the tab) and `outages-settings` draw them, off every display, as a closed
    /// window does: kept for the next snapshot, they never count as on screen, so a snapshot asks for no round.
    static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "outages") { QAState(store.state) }
      QA.registerWindow(id: "outages") { window("outages", OutagesView(store: store).frame(width: 624, height: 440)) }
      QA.registerWindow(id: "outages-settings") {
        // The window's width less the sidebar and the paddings of the settings' scroll view (SettingsView).
        window("outages-settings", OutagesSettingsView(store: store).frame(width: 680 - 56 - 10 - 18).padding(.vertical, 6))
      }
      QA.register(command: "outages") { arguments in
        let pressed = try QAPermissions.pressRow(
          arguments,
          needs: permissionNeeds,
          statuses: store.permissionStatuses,
          turnOn: { store.send(.turnOnTapped($0)) },
          restart: { store.send(.restartTapped) }
        )
        if pressed { return }
        let known = ["region", "operator", "queue", "day", "notch", "notify", "now", "refresh"]
        guard !arguments.isEmpty, arguments.keys.allSatisfy(known.contains) else {
          throw QAError(
            "outages takes region= operator= queue= day=today|tomorrow notch=on|off notify=on|off now=<ISO 8601>|clear refresh, press=turnOn|restart"
          )
        }
        if let region = arguments["region"] { store.send(.regionChosen(region)) }
        if let id = arguments["operator"] { store.send(.operatorChosen(id)) }
        if let queue = arguments["queue"] { store.send(.queueChosen(queue)) }
        let switches: [(String, (Bool) -> OutagesFeature.Action)] = [
          ("notch", OutagesFeature.Action.notchToggled),
          ("notify", OutagesFeature.Action.notificationsToggled),
        ]
        for (name, action) in switches {
          guard let value = arguments[name] else { continue }
          guard ["on", "off"].contains(value) else { throw QAError("\(name)= takes on or off") }
          store.send(action(value == "on"))
        }
        if let day = arguments["day"] {
          guard let shown = ["today": OutagesFeature.ShownDay.today, "tomorrow": .tomorrow][day] else {
            throw QAError("day takes today or tomorrow")
          }
          store.send(.dayChosen(shown))
        }
        if let now = arguments["now"] {
          guard now == "clear" || isoDate(now) != nil else { throw QAError("now takes an ISO 8601 time, or clear") }
          qaNow.setValue(now == "clear" ? nil : isoDate(now))
          store.send(.tick)
        }
        if arguments["refresh"] != nil { store.send(.refresh) }
      }
    }

    /// A window off every display with the view, made at its first snapshot.
    private static func window(_ id: String, _ view: some View) -> NSWindow {
      let window = windows[id] ?? {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
          rootView: view
            .font(.system(size: 13))
            .foregroundStyle(VortexColor.primaryText)
            .background(VortexColor.windowBackground)
        )
        windows[id] = window
        return window
      }()
      window.setFrame(QA.offscreen(CGRect(origin: .zero, size: window.contentView?.fittingSize ?? .zero)), display: false)
      return window
    }
  }

  /// The state section `outages`.
  private struct QAState: Encodable {
    var region: String?
    var operatorID: String?
    var queue: String?
    var showsInNotch: Bool
    var notifies: Bool
    var goneQueue: String?
    /// The source of the schedule shown, by its file in DataFolder/Outages/.
    var source: String?
    var fetched: Date?
    var updated: Date?
    /// Each day shown, by its Kyiv date: its status, and its half-hours as "." on, "X" off, "~" maybe, "?" unknown.
    var days: [String: String]
    var notice: String?
    var now: Date
    var readsKyivTime: Bool
    var isStale: Bool
    var updateFailed: Bool
    var couldNotUpdate: Bool
    /// "on at 2026-12-02T14:00:00Z".
    var nextChange: String?
    var indicator: [String]?
    var flashes: Int

    @MainActor
    init(_ state: OutagesFeature.State) {
      region = state.settings.region
      operatorID = state.settings.operatorID
      queue = state.settings.queue
      showsInNotch = state.settings.showsInNotch
      notifies = state.settings.notifies
      goneQueue = state.goneQueue
      source = state.schedule?.source.savedFile.deletingPathExtension().lastPathComponent
      fetched = state.schedule?.fetched
      updated = state.schedule?.updated
      days = Dictionary(
        uniqueKeysWithValues: (state.schedule?.days ?? []).map { day in
          (String(format: "%04ld-%02ld-%02ld", day.day.year, day.day.month, day.day.day), "\(day.status) \(day.slots.pattern)")
        }
      )
      notice = state.schedule?.notice
      now = state.now
      readsKyivTime = state.readsKyivTime
      isStale = state.isStale
      updateFailed = state.updateFailed
      couldNotUpdate = state.couldNotUpdate
      nextChange = state.schedule?.nextChange(after: state.now).map { "\($0.state) at \($0.start.ISO8601Format())" }
      indicator = state.indicator.map { indicator in
        (indicator.leading + indicator.trailing).map { item in
          switch item {
          case let .symbol(name): name
          case let .text(text): text
          case let .progress(value): "\(value)"
          }
        }
      }
      flashes = state.flashes
    }
  }
#endif
