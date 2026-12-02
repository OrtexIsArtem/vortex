import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// Power outage schedules for Ukraine: the person picks their region, its operator and their queue, and sees today's
/// and tomorrow's schedule half-hour by half-hour, with the time to the next change. A round every 15 minutes reads the
/// region's sources in order; the notch and a notification can warn ten minutes before an outage.
@Reducer
struct OutagesFeature: Sendable {
  static let id: FeatureID = "outages"
  /// A round every 15 minutes, a minute either way at random, so that Macs don't all ask at once.
  static let pollInterval: TimeInterval = 15 * 60
  static let pollJitter: TimeInterval = 60
  /// Each failed round in a row doubles the wait, to two hours at most.
  static let longestWait: TimeInterval = 2 * 3600
  /// The network comes back a few seconds after the Mac wakes: the round after a wake waits this long.
  static let wakeDelay: TimeInterval = 3
  /// A schedule no round has confirmed for an hour is stale: it stays as it was, and the tab says it couldn't update.
  static let staleAge: TimeInterval = 3600
  /// The notch flashes, and the notification comes, this long before an outage.
  static let warning: TimeInterval = 10 * 60
  static let warningID = "outages.off"
  /// The notch's flash before an outage: the schedule's red.
  static let flashColor = ColorValue(hex: 0xFF453A)

  @ObservableState
  struct State: Equatable {
    @Shared(.outagesSettings) var settings
    @Shared(.notchIndicators) var indicators
    /// What macOS says about notifications, read by the shell: the settings row.
    @SharedReader(.permissionStatuses) var permissionStatuses
    /// The feature runs, see `FeatureModule.setEnabled`.
    var isEnabled = false
    /// The chosen queue's last good schedule.
    var schedule: OutageSchedule?
    /// The latest round gave no schedule, as a source failed.
    var updateFailed = false
    /// The latest round found the queue in no source that answered: the operator renumbered its queues.
    var sourcesLackQueue = false
    /// Rounds failed in a row.
    var failures = 0
    /// When the next round is due: 15 minutes after the last, its back-off after a failed one, and never while one is
    /// under way, a wake's from the wake on. The tab asks sooner only once it has passed.
    var nextRound = Date.distantPast
    /// The day the tab shows.
    var shownDay = ShownDay.today
    /// The time the views and the notch read, set as the clock moves.
    var now = Date.distantPast
    /// The Mac reads Kyiv's time; if not, the times say they are Kyiv's.
    var readsKyivTime = true
    /// Grows by one at each warning while the notch shows the schedule: the notch flashes once.
    var flashes = 0

    init() {}

    var region: Region? {
      Region.all.first { $0.id == settings.region }
    }

    var chosenOperator: Operator? {
      region?.operators.first { $0.id == settings.operatorID }
    }

    /// The saved queue, while its operator numbers its queues so: the one rounds ask for.
    var queue: String? {
      guard let queue = settings.queue, chosenOperator?.queues.queues.contains(queue) == true else { return nil }
      return queue
    }

    /// A saved queue its operator no longer has, by the registry or by every source that answered: the person picks
    /// another.
    var goneQueue: String? {
      guard let queue = settings.queue, let chosenOperator else { return nil }
      return sourcesLackQueue || !chosenOperator.queues.queues.contains(queue) ? queue : nil
    }

    /// No round has confirmed the schedule for an hour.
    var isStale: Bool {
      schedule.map { now.timeIntervalSince($0.fetched) > OutagesFeature.staleAge } ?? false
    }

    /// The tab says it couldn't update: the latest round failed, and no schedule came in the last hour.
    var couldNotUpdate: Bool {
      updateFailed && (schedule == nil || isStale)
    }

    /// A stale schedule stays as it was while rounds fail, and the tab's footer and the widget say by it that it
    /// couldn't update.
    var keepsStaleSchedule: Bool {
      updateFailed && isStale
    }

    /// What the tab's headline and the widget say of `day`: its schedule, or why there's none to draw.
    func headline(_ day: KyivDay) -> Headline {
      guard let schedule else { return couldNotUpdate ? .couldNotUpdate : .updating }
      return switch schedule.day(day)?.status {
      case .published, .noOutages: .schedule
      case .emergency: .emergency
      case .waiting, .unknown, nil: .noSchedule
      }
    }

    /// An outage that starts within ten minutes.
    var upcomingOutage: Period? {
      schedule?.periods(from: now).first { period in
        period.state == .off && period.start > now && period.start.timeIntervalSince(now) <= OutagesFeature.warning
      }
    }

    /// While the schedule says off, a slashed bolt and until when; a flash at each warning.
    var indicator: NotchIndicator? {
      guard isEnabled, settings.showsInNotch else { return nil }
      var indicator = NotchIndicator(leading: [], trailing: [], priority: 5, flash: flashes, flashColor: OutagesFeature.flashColor)
      if let period = schedule?.periods(from: now).first, period.state == .off {
        let end = period.end.kyivEnd(seenAt: now)
        indicator.leading = [.symbol("bolt.slash")]
        indicator.trailing = [
          .text(
            readsKyivTime
              ? String(localized: "until \(end)", bundle: .module)
              : String(localized: "until \(end) Kyiv time", bundle: .module)
          ),
        ]
      }
      return indicator
    }
  }

  enum ShownDay: CaseIterable, Sendable {
    case today
    case tomorrow
  }

  /// What the tab's headline and the widget say of a day.
  enum Headline: Equatable, Sendable {
    /// Its periods: published, or with no outages.
    case schedule
    /// Emergency outages instead of the schedule.
    case emergency
    /// The source has none for the day: none today, or tomorrow's isn't out yet.
    case noSchedule
    /// No schedule yet: the first round is under way.
    case updating
    /// No schedule, and the latest round failed.
    case couldNotUpdate
  }

  enum Action: Equatable, Sendable {
    case start
    case stop
    case regionChosen(String)
    case operatorChosen(String)
    case queueChosen(String)
    case dayChosen(ShownDay)
    /// A link of the tab or the settings: the operator's pages, a source's.
    case linkTapped(URL)
    /// The tab shows in the open window: a round if the schedule is over 15 minutes old and no round or wait is under
    /// way, and a tick each minute.
    case tabShown
    case tabHidden
    case notchToggled(Bool)
    case notificationsToggled(Bool)
    case settingsShown
    /// "Turn on" in the notifications row of the settings: the shell's page.
    case turnOnTapped(Permission)
    case restartTapped
    /// A round now: the poll's time, or QA's `outages refresh`.
    case refresh
    case lastGoodLoaded(OutageSchedule?)
    case roundEnded(queue: String, RoundResult, afterWake: Bool)
    /// The clock moved on: at each ten minutes, and each minute while the tab shows.
    case tick
    case powerChanged(PowerEvent)
  }

  @Dependency(\.continuousClock) var clock
  @Dependency(\.date.now) var now
  @Dependency(\.fileClient) var files
  @Dependency(\.internetClient) var internet
  @Dependency(\.notificationClient) var notifications
  @Dependency(\.permissionPage) var permissionPage
  @Dependency(\.permissionsClient) var permissions
  @Dependency(\.systemClient) var system
  @Dependency(\.timeZone) var timeZone
  @Dependency(\.withRandomNumberGenerator) var withRandomNumberGenerator

  private enum CancelID {
    case load
    case round
    case poll
    case ticks
    case minuteTicks
    case power
  }

  init() {}

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .start:
        state.isEnabled = true
        return .merge(clockMoved(&state), ticks(), powerEvents(), loadThenRefresh(state))

      case .stop:
        state.isEnabled = false
        state.schedule = nil
        state.updateFailed = false
        state.sourcesLackQueue = false
        state.failures = 0
        return .merge(
          [CancelID.load, .round, .poll, .ticks, .minuteTicks, .power].map { Effect<Action>.cancel(id: $0) }
        )

      case let .regionChosen(id):
        guard id != state.settings.region, let region = Region.all.first(where: { $0.id == id }) else { return .none }
        // The first operator, as most regions have only one; the queue is the person's to pick.
        state.$settings.withLock {
          $0.region = id
          $0.operatorID = region.operators.first?.id
          $0.queue = nil
        }
        return queueChanged(&state)

      case let .operatorChosen(id):
        guard id != state.settings.operatorID, state.region?.operators.contains(where: { $0.id == id }) == true else {
          return .none
        }
        state.$settings.withLock {
          $0.operatorID = id
          $0.queue = nil
        }
        return queueChanged(&state)

      case let .queueChosen(queue):
        guard queue != state.settings.queue, state.chosenOperator?.queues.queues.contains(queue) == true else { return .none }
        state.$settings.withLock { $0.queue = queue }
        return queueChanged(&state)

      case let .dayChosen(day):
        state.shownDay = day
        return .none

      case let .linkTapped(url):
        return .run { _ in await files.open(url) }

      case .tabShown:
        let isOld = state.schedule.map { now.timeIntervalSince($0.fetched) > Self.pollInterval } ?? true
        let isDue = isOld && now >= state.nextRound
        return .merge(clockMoved(&state), minuteTicks(), isDue ? refresh(&state) : .none)

      case .tabHidden:
        return .cancel(id: CancelID.minuteTicks)

      case let .notchToggled(isOn):
        state.$settings.withLock { $0.showsInNotch = isOn }
        return .none

      case let .notificationsToggled(isOn):
        state.$settings.withLock { $0.notifies = isOn }
        guard isOn, state.permissionStatuses[.notifications]?.isOn != true else { return .none }
        return .run { _ in await permissionPage.open(.notifications) }

      case .settingsShown:
        // The notifications row shows what macOS says now.
        return .run { _ in await permissions.refresh() }

      case let .turnOnTapped(permission):
        return .run { _ in await permissionPage.open(permission) }

      case .restartTapped:
        return .run { _ in await system.relaunch() }

      case .refresh:
        return refresh(&state)

      case let .lastGoodLoaded(schedule):
        // Shown with its age until the round gives a new one: never in place of a newer schedule.
        if state.schedule == nil, let schedule, schedule.queue == state.queue {
          state.schedule = schedule
        }
        return .merge(clockMoved(&state), refresh(&state))

      case let .roundEnded(queue, result, afterWake):
        guard state.isEnabled, queue == state.queue else { return .none }
        switch result {
        case let .updated(schedule):
          state.schedule = schedule
          state.updateFailed = false
          state.sourcesLackQueue = false
          state.failures = 0
          return .merge(clockMoved(&state), poll(after: jitteredInterval(), &state))
        case .queueGone:
          state.schedule = nil
          state.updateFailed = false
          state.sourcesLackQueue = true
          state.failures = 0
          return poll(after: jitteredInterval(), &state)
        case let .failed(lacksQueue):
          // A source that answered without the queue takes the schedule shown away: it may be of a queue that's gone.
          if lacksQueue { state.schedule = nil }
          state.updateFailed = true
          state.sourcesLackQueue = false
          // A wake's round may still beat the network: its failure doesn't add to the back-off.
          if !afterWake { state.failures += 1 }
          return poll(after: min(Self.pollInterval * pow(2, Double(state.failures)), Self.longestWait), &state)
        }

      case .tick:
        return clockMoved(&state)

      case .powerChanged(.willSleep):
        // Nothing is asked while the Mac sleeps; a wake asks once the network is back.
        return .merge(.cancel(id: CancelID.poll), .cancel(id: CancelID.round))

      case .powerChanged(.didWake):
        return .merge(clockMoved(&state), ticks(), refresh(&state, afterWake: true))
      }
    }
    .onChange(of: \.indicator) { _, indicator in
      Reduce { state, _ in
        state.$indicators.withLock { $0[Self.id] = indicator }
        return .none
      }
    }
  }

  /// A new region, operator or queue: what was shown belonged to the old one.
  private func queueChanged(_ state: inout State) -> Effect<Action> {
    state.schedule = nil
    state.updateFailed = false
    state.sourcesLackQueue = false
    state.failures = 0
    return .merge(.cancel(id: CancelID.round), .cancel(id: CancelID.poll), loadThenRefresh(state))
  }

  /// The last good schedule saved for the chosen queue, shown with its age, then a round.
  private func loadThenRefresh(_ state: State) -> Effect<Action> {
    guard state.isEnabled, let sources = state.chosenOperator?.sources, let queue = state.queue else { return .none }
    return .run { send in
      await send(.lastGoodLoaded(await Fetch.lastGood(sources, queue: queue, files: files)))
    }
    .cancellable(id: CancelID.load, cancelInFlight: true)
  }

  /// A round over the operator's sources now, or after a wake once the network is back. The next poll is set as it
  /// ends; till then, the tab asks for no other.
  private func refresh(_ state: inout State, afterWake: Bool = false) -> Effect<Action> {
    guard state.isEnabled, let sources = state.chosenOperator?.sources, let queue = state.queue else { return .none }
    state.nextRound = .distantFuture
    return .merge(
      .cancel(id: CancelID.poll),
      .run { send in
        if afterWake { try await clock.sleep(for: .seconds(Self.wakeDelay)) }
        let result = await Fetch.round(sources, queue: queue, now: now, internet: internet, files: files)
        await send(.roundEnded(queue: queue, result, afterWake: afterWake))
      }
      .cancellable(id: CancelID.round, cancelInFlight: true)
    )
  }

  /// The next round, `seconds` on; the tab waits for it too.
  private func poll(after seconds: TimeInterval, _ state: inout State) -> Effect<Action> {
    state.nextRound = now + seconds
    return .run { send in
      try await clock.sleep(for: .seconds(seconds))
      await send(.refresh)
    }
    .cancellable(id: CancelID.poll, cancelInFlight: true)
  }

  /// 15 minutes, a minute either way.
  private func jitteredInterval() -> TimeInterval {
    Self.pollInterval + withRandomNumberGenerator { Double.random(in: -Self.pollJitter...Self.pollJitter, using: &$0) }
  }

  /// A tick at each ten minutes of the clock: the half-hours, when the schedule moves on, and ten minutes before each,
  /// when an outage is warned of. Kyiv's clocks are whole hours off UTC, so their tens are UTC's.
  private func ticks() -> Effect<Action> {
    .run { send in
      while true {
        let past = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600)
        try await clock.sleep(for: .seconds(600 - past))
        await send(.tick)
      }
    }
    .cancellable(id: CancelID.ticks, cancelInFlight: true)
  }

  /// A tick each minute while the tab shows: its countdown.
  private func minuteTicks() -> Effect<Action> {
    .run { send in
      for await _ in clock.timer(interval: .seconds(60)) {
        await send(.tick)
      }
    }
    .cancellable(id: CancelID.minuteTicks, cancelInFlight: true)
  }

  private func powerEvents() -> Effect<Action> {
    .run { send in
      for await event in system.powerEvents() {
        await send(.powerChanged(event))
      }
    }
    .cancellable(id: CancelID.power, cancelInFlight: true)
  }

  /// The clock moved: the time the views and the notch read, whether the Mac reads Kyiv's time, and the warning ten
  /// minutes before an outage, once for each: a flash, a notification, as the settings say.
  private func clockMoved(_ state: inout State) -> Effect<Action> {
    state.now = now
    state.readsKyivTime = state.now.readsKyivTime(in: timeZone)
    guard let outage = state.upcomingOutage, outage.start != state.settings.warnedOutage else { return .none }
    state.$settings.withLock { $0.warnedOutage = outage.start }
    if state.settings.showsInNotch { state.flashes += 1 }
    guard state.settings.notifies, let queue = state.queue, let scheme = state.chosenOperator?.queues else { return .none }
    let title = String(
      localized: "No power from \(outage.start.kyivClock()) to \(outage.end.kyivEnd(seenAt: state.now))",
      bundle: .module
    )
    let queueName = String(localized: scheme.name(queue))
    let message = state.readsKyivTime ? queueName : String(localized: "\(queueName), Kyiv time", bundle: .module)
    return .run { _ in await notifications.post(Self.warningID, title, message, []) }
  }
}
