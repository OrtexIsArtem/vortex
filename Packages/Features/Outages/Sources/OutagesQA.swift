#if DEBUG
  import ComposableArchitecture
  import SwiftUI
  import VortexCore
  import VortexPlatform

  /// QA mode's time for the feature, set by `outages now=`: recorded schedules are shown on their own day.
  let qaNow = LockIsolated<Date?>(nil)

  extension OutagesModule {
    private static var isRegistered = false

    /// QA mode's `outages` command, each argument as the person's or the clock's:
    /// - `region=<id>`, `operator=<id>`, `queue=<name>`, `day=today|tomorrow`: the menus, only with what they offer
    ///   (`checkChoice`), and the day;
    /// - `possible=on|off`, `notch=on|off`, `notify=on|off`: the switches of possible outages and of the two warnings,
    ///   as the settings flip them;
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
      QA.registerSnapshotWindow(id: "outages") {
        OutagesView(store: store)
          .frame(width: VortexMetrics.windowSize.width - VortexMetrics.sidebarWidth, height: VortexMetrics.windowSize.height)
      }
      QA.registerSnapshotWindow(id: "outages-settings") {
        // The window's width less the sidebar and the paddings of the settings' scroll view (SettingsView).
        OutagesSettingsView(store: store)
          .frame(width: VortexMetrics.windowSize.width - VortexMetrics.sidebarWidth - 10 - 18)
          .padding(.vertical, 6)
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
        let known = ["region", "operator", "queue", "day", "possible", "notch", "notify", "now", "refresh"]
        guard !arguments.isEmpty, arguments.keys.allSatisfy(known.contains) else {
          throw QAError(
            "outages takes region= operator= queue= day=today|tomorrow possible=on|off notch=on|off notify=on|off now=<ISO 8601>|clear refresh, press=turnOn|restart"
          )
        }
        // Every argument is checked before any applies, so a refused command changes nothing.
        try checkChoice(arguments, store.settings)
        let possible = try QA.onOff("possible", in: arguments)
        let notch = try QA.onOff("notch", in: arguments)
        let notify = try QA.onOff("notify", in: arguments)
        let days = ["today": OutagesFeature.ShownDay.today, "tomorrow": .tomorrow]
        if let day = arguments["day"], days[day] == nil { throw QAError("day takes today or tomorrow") }
        if let now = arguments["now"], now != "clear", isoDate(now) == nil {
          throw QAError("now takes an ISO 8601 time, or clear")
        }
        if let region = arguments["region"] { store.send(.regionChosen(region)) }
        if let id = arguments["operator"] { store.send(.operatorChosen(id)) }
        if let queue = arguments["queue"] { store.send(.queueChosen(queue)) }
        if let possible { store.send(.possibleOutagesToggled(possible)) }
        if let notch { store.send(.notchToggled(notch)) }
        if let notify { store.send(.notificationsToggled(notify)) }
        if let day = arguments["day"].flatMap({ days[$0] }) { store.send(.dayChosen(day)) }
        if let now = arguments["now"] {
          qaNow.setValue(now == "clear" ? nil : isoDate(now))
          store.send(.tick)
        }
        if arguments["refresh"] != nil { store.send(.refresh) }
      }
    }

    /// `region=`, `operator=` and `queue=` as the menus offer them, each in the choice the ones before leave: a region of
    /// the list; an operator of that region; a queue of that operator, a new region's first unless `operator=` names
    /// another. Throws for any other, before anything applies.
    static func checkChoice(_ arguments: [String: String], _ settings: OutagesSettings) throws {
      var region = Region.all.first { $0.id == settings.region }
      var chosenOperator = settings.chosenOperator
      if let id = arguments["region"], id != settings.region {
        guard let new = Region.all.first(where: { $0.id == id }) else {
          throw QAError("region takes one of \(Region.all.map(\.id).joined(separator: ", "))")
        }
        region = new
        chosenOperator = new.operators.first
      }
      if let id = arguments["operator"] {
        guard let region else { throw QAError("operator takes an operator of the region: choose region= first") }
        guard let named = region.operators.first(where: { $0.id == id }) else {
          throw QAError("operator takes \(region.operators.map(\.id).joined(separator: " or ")) in \(region.id)")
        }
        chosenOperator = named
      }
      if let queue = arguments["queue"] {
        guard let chosenOperator else { throw QAError("queue takes a queue of the operator: choose region= first") }
        let queues = chosenOperator.queues.queues
        guard queues.contains(queue) else {
          throw QAError("queue takes one of \(chosenOperator.id)'s, \(queues.first ?? "")…\(queues.last ?? "")")
        }
      }
    }
  }

  /// The state section `outages`.
  private struct QAState: Encodable {
    var region: String?
    var operatorID: String?
    var queue: String?
    var showsPossibleOutages: Bool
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
    /// The notice says emergency outages are on.
    var emergencyOutages: Bool
    var now: Date
    var readsKyivTime: Bool
    var isStale: Bool
    /// How the latest round ended: updated, failed or queueGone; nil before it ends.
    var lastRound: String?
    /// "on at 2026-12-02T14:00:00Z", and while the yellow touches it, "possibly at 2026-12-02T14:30:00Z".
    var nextChange: String?
    var indicator: [String]?
    var flashes: Int

    @MainActor
    init(_ state: OutagesFeature.State) {
      region = state.settings.region
      operatorID = state.settings.operatorID
      queue = state.settings.queue
      showsPossibleOutages = state.settings.showsPossibleOutages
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
      notice = state.schedule?.notice?.text
      emergencyOutages = state.schedule?.notice?.isEmergency == true
      now = state.now
      readsKyivTime = state.readsKyivTime
      isStale = state.isStale
      lastRound = state.lastRound.map { "\($0)" }
      nextChange = state.schedule?.nextChange(after: state.now).map { change in
        "\(change.period.state) at \(change.period.start.ISO8601Format())"
          + (change.possibly.map { ", possibly at \($0.ISO8601Format())" } ?? "")
      }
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
