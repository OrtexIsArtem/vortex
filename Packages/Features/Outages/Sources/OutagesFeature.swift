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
  /// When that round fails, one more comes this long after it.
  static let wakeRetry: TimeInterval = 60
  /// A schedule no round has confirmed for an hour is stale: it stays as it was, and the tab says it couldn't update.
  static let staleAge: TimeInterval = 3600
  /// The notch flashes, and the notification comes, this long before an outage.
  static let warning: TimeInterval = 10 * 60
  static let warningID = "outages.off"
  /// The notch's flash before an outage: the schedule's red.
  static let flashColor = ColorValue(hex: 0xFF453A)

  @ObservableState
  struct State: Equatable {
    @Shared var settings: OutagesSettings
    @Shared(.notchIndicators) var indicators
    /// What macOS says about notifications, read by the shell: the settings row.
    @SharedReader(.permissionStatuses) var permissionStatuses
    /// The feature runs, see `FeatureModule.setEnabled`.
    var isEnabled = false
    /// The chosen queue's last good schedule.
    var schedule: OutageSchedule?
    /// How the latest round for the queue ended; nil before it ends.
    var lastRound: LastRound?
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

    /// On the person's settings; the widgets' sample has its own, and never reads theirs.
    init(settings: Shared<OutagesSettings> = Shared(.outagesSettings)) {
      _settings = settings
    }

    var region: Region? {
      Region.all.first { $0.id == settings.region }
    }

    var chosenOperator: Operator? {
      settings.chosenOperator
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
      return lastRound == .queueGone || !chosenOperator.queues.queues.contains(queue) ? queue : nil
    }

    /// What the widgets ask the person to choose in the tab instead of showing a schedule: the region first, as its
    /// operator numbers the queues, then the queue, or another for one its operator no longer has; nil once a queue is
    /// chosen.
    var prompt: Prompt? {
      if chosenOperator != nil, let goneQueue { return .anotherQueue(goneQueue) }
      guard queue == nil else { return nil }
      return region == nil ? .regionAndQueue : .queue
    }

    enum Prompt: Equatable, Sendable {
      case regionAndQueue
      case queue
      case anotherQueue(String)
    }

    /// No round has confirmed the schedule for an hour.
    var isStale: Bool {
      schedule.map { now.timeIntervalSince($0.fetched) > OutagesFeature.staleAge } ?? false
    }

    /// A stale schedule of today stays as it was while rounds fail, and the tab's footer and the widget say by it that
    /// it couldn't update. Without today nothing of it shows, and the headline says so instead.
    var keepsStaleSchedule: Bool {
      lastRound == .failed && isStale && schedule?.day(KyivDay(now)) != nil
    }

    /// The tab's footer says so too, unless the headline of the day shown already does: on Tomorrow while the schedule
    /// lacks it, only the headline says it couldn't update.
    var footerSaysCouldNotUpdate: Bool {
      keepsStaleSchedule && headline(shownDate) != .couldNotUpdate
    }

    /// The operator's schedule page the footer's disclaimer links, which calls the schedules ones from open sources:
    /// nil while the schedule shown is the operator's own, YASNO's or its site's, not a mirror's.
    var disclaimerPage: URL? {
      if let schedule, !schedule.source.isMirror { return nil }
      return chosenOperator?.schedulePage
    }

    /// `shownDay`'s date in Kyiv.
    var shownDate: KyivDay {
      shownDay == .today ? KyivDay(now) : KyivDay(now).next
    }

    /// What the tab's headline and the widget say of `day`: its schedule, or why there's none to draw. A day the
    /// schedule lacks, or no schedule, says how the latest round ended: under way, failed, or none for the day.
    func headline(_ day: KyivDay) -> Headline {
      switch schedule?.day(day)?.status {
      case .published, .noOutages: .schedule
      case .emergency: .emergency
      case .waiting, .unknown: .noSchedule
      case nil:
        switch lastRound {
        case nil: .updating
        case .failed: .couldNotUpdate
        case .updated, .queueGone: .noSchedule
        }
      }
    }

    /// The next outage, from ten minutes before it starts or, while possible outages show, before the yellow that may
    /// bring it forward, until it starts.
    var upcomingOutage: Change? {
      guard let periods = schedule?.periods(from: now) else { return nil }
      let changes = zip(periods, periods.dropFirst()).lazy.map { Change(to: $1, from: $0) }
      guard let outage = changes.first(where: { $0.period.state == .off }) else { return nil }
      let warning = (settings.showsPossibleOutages ? outage.possibly : nil) ?? outage.period.start
      return warning.timeIntervalSince(now) <= OutagesFeature.warning ? outage : nil
    }

    /// The change the widget's header counts down to, on or off. Nil when the header names the feature instead: no
    /// queue or a gone one, no schedule or a stale one, which says it couldn't update, or no known next change.
    var headerChange: Change? {
      guard queue != nil, goneQueue == nil, !keepsStaleSchedule, let change = schedule?.nextChange(after: now),
            change.period.state != .unknown
      else { return nil }
      return change
    }

    /// Why "Now" has no periods to draw, in the tab's words: today's headline while today has no schedule, "No schedule
    /// for today" too, as the snail's middle says it; nil with today's schedule, a stale one too, as its header says.
    var whyNoPeriods: Headline? {
      let headline = headline(KyivDay(now))
      return headline == .schedule ? nil : headline
    }

    /// What the snail's middle says under the queue: the time to the change the widget's header counts down to; with no
    /// change known ahead, the state now, as "Now"'s current period names it; or why there are none, as "Now" says it.
    var spiralCentre: SpiralCentre {
      if let whyNoPeriods { return .why(whyNoPeriods) }
      // As the header says by a stale schedule.
      if keepsStaleSchedule { return .why(.couldNotUpdate) }
      if let headerChange { return .countdown(headerChange) }
      return .state(schedule?.periods(from: now).first?.state ?? .unknown)
    }

    /// A half-hour as the grid draws it: the yellow as on while possible outages are hidden.
    func shown(_ slot: SlotState) -> SlotState {
      slot == .maybe && !settings.showsPossibleOutages ? .on : slot
    }

    /// While the schedule says off, a slashed bolt and until when; a flash at each warning.
    var indicator: NotchIndicator? {
      guard isEnabled, settings.showsInNotch else { return nil }
      var indicator = NotchIndicator(leading: [], trailing: [], priority: .situation, flash: flashes, flashColor: OutagesFeature.flashColor)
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

  /// A round after a wake, which may beat the network: the first, 3 s after the wake, and when it fails, one retry a
  /// minute later. Neither failure adds to the back-off.
  enum WakeRound: Equatable, Sendable {
    case first
    case retry
  }

  /// How a round ended, as the tab and the widget tell it.
  enum LastRound: Equatable, Sendable {
    case updated
    /// No schedule came, as a source failed.
    case failed
    /// The queue is in no source that answered: the operator renumbered its queues.
    case queueGone
  }

  /// What the tab's headline and the widget say of a day.
  enum Headline: Equatable, Sendable {
    /// Its periods: published, or with no outages.
    case schedule
    /// Emergency outages instead of the schedule.
    case emergency
    /// The source has none for the day: none today, or tomorrow's isn't out yet.
    case noSchedule
    /// None for the day yet: the first round is under way.
    case updating
    /// None for the day, and the latest round failed.
    case couldNotUpdate
  }

  /// What the snail's middle says under the queue.
  enum SpiralCentre: Equatable, Sendable {
    /// "power back in" or "outage in", then the time to the change.
    case countdown(Change)
    /// No change known ahead: the power is on, or off, or now has no schedule on a day that has one.
    case state(SlotState)
    /// Nothing to count on, and why, in "Now"'s words: today's headline; by today's schedule, "Couldn't update" while
    /// it's stale, as the header says.
    case why(Headline)
  }

  enum Action: Equatable, Sendable {
    case start
    case stop
    case regionChosen(String)
    case operatorChosen(String)
    case queueChosen(String)
    case possibleOutagesToggled(Bool)
    case dayChosen(ShownDay)
    /// A link of the tab or the settings: the operator's pages, a source's.
    case linkTapped(URL)
    /// The tab shows in the open window: a round if the schedule is over 15 minutes old and no round or wait is under
    /// way.
    case tabShown
    case notchToggled(Bool)
    case notificationsToggled(Bool)
    case settingsShown
    /// "Turn on" in the notifications row of the settings: the shell's page.
    case turnOnTapped(Permission)
    case restartTapped
    /// A round now: the poll's time, or QA's `outages refresh`.
    case refresh
    case lastGoodLoaded(OutageSchedule?)
    case roundEnded(queue: String, RoundResult, wake: WakeRound?)
    /// The clock moved on: at each minute.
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
        state.lastRound = nil
        state.failures = 0
        return .merge(
          [CancelID.load, .round, .poll, .ticks, .power].map { Effect<Action>.cancel(id: $0) }
        )

      case let .regionChosen(id):
        guard id != state.settings.region, let region = Region.all.first(where: { $0.id == id }) else { return .none }
        // The first operator, as most regions have only one; the queue is the person's to pick.
        state.$settings.withLock {
          $0.region = id
          $0.operatorID = region.operators.first?.id
          $0.queue = nil
        }
        return operatorChanged(&state)

      case let .operatorChosen(id):
        guard id != state.settings.operatorID, state.region?.operators.contains(where: { $0.id == id }) == true else {
          return .none
        }
        state.$settings.withLock {
          $0.operatorID = id
          $0.queue = nil
        }
        return operatorChanged(&state)

      case let .queueChosen(queue):
        guard queue != state.settings.queue, state.chosenOperator?.queues.queues.contains(queue) == true else { return .none }
        state.$settings.withLock { $0.queue = queue }
        return queueChanged(&state)

      case let .possibleOutagesToggled(isOn):
        state.$settings.withLock { $0.showsPossibleOutages = isOn }
        return .none

      case let .dayChosen(day):
        state.shownDay = day
        return .none

      case let .linkTapped(url):
        return .run { _ in await files.open(url) }

      case .tabShown:
        let isOld = state.schedule.map { now.timeIntervalSince($0.fetched) > Self.pollInterval } ?? true
        let isDue = isOld && now >= state.nextRound
        return .merge(clockMoved(&state), isDue ? refresh(&state) : .none)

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

      case let .roundEnded(queue, result, wake):
        guard state.isEnabled, queue == state.queue else { return .none }
        switch result {
        case let .updated(schedule):
          state.schedule = schedule
          state.lastRound = .updated
          state.failures = 0
          return .merge(clockMoved(&state), poll(after: jitteredInterval(), &state))
        case .queueGone:
          state.schedule = nil
          state.lastRound = .queueGone
          state.failures = 0
          return poll(after: jitteredInterval(), &state)
        case let .failed(lacksQueue):
          // A source that answered without the queue takes the schedule shown away: it may be of a queue that's gone.
          if lacksQueue { state.schedule = nil }
          state.lastRound = .failed
          // A wake's round may still beat the network: it is tried once more a minute later, and neither failure adds
          // to the back-off.
          if wake == .first { return refresh(&state, wake: .retry) }
          if wake == nil { state.failures += 1 }
          return poll(after: min(Self.pollInterval * pow(2, Double(state.failures)), Self.longestWait), &state)
        }

      case .tick:
        return clockMoved(&state)

      case .powerChanged(.willSleep):
        // Nothing is asked while the Mac sleeps; a wake asks once the network is back.
        return .merge(.cancel(id: CancelID.poll), .cancel(id: CancelID.round))

      case .powerChanged(.didWake):
        return .merge(clockMoved(&state), ticks(), refresh(&state, wake: .first))
      }
    }
    .onChange(of: \.indicator) { _, indicator in
      Reduce { state, _ in
        state.$indicators.withLock { $0[Self.id] = indicator }
        return .none
      }
    }
  }

  /// A new region or operator: the saved answers of every source it doesn't ask go, as no round would read or replace
  /// them again, but not a Retry-After yet to pass, and the round it cancels removes what it saves on its way out
  /// (`refresh`); then as for a new queue.
  private func operatorChanged(_ state: inout State) -> Effect<Action> {
    let unasked = Set(Region.all.flatMap(\.operators).flatMap(\.sources)).subtracting(state.chosenOperator?.sources ?? [])
    return .merge(
      .run { _ in
        for source in unasked { await SavedAnswers.remove(source, now: now, files: files) }
      },
      queueChanged(&state)
    )
  }

  /// A new region, operator or queue: what was shown belonged to the old one.
  private func queueChanged(_ state: inout State) -> Effect<Action> {
    state.schedule = nil
    state.lastRound = nil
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

  /// A round over the operator's sources now, or after a wake once the network is back, or its retry a minute after.
  /// The next poll is set as it ends; till then, the tab asks for no other.
  private func refresh(_ state: inout State, wake: WakeRound? = nil) -> Effect<Action> {
    guard state.isEnabled, let sources = state.chosenOperator?.sources, let queue = state.queue else { return .none }
    state.nextRound = .distantFuture
    return .merge(
      .cancel(id: CancelID.poll),
      .run { [settings = state.$settings] send in
        if let wake { try await clock.sleep(for: .seconds(wake == .first ? Self.wakeDelay : Self.wakeRetry)) }
        let result = await Fetch.round(sources, queue: queue, now: now, internet: internet, files: files)
        // A new region or operator cancels the round, but not what it saves on its way out, which may land after the
        // change's removal: POE's table once the request for its regimes fails, or a save under way. So, once over, the
        // round removes the answers of its sources the choice no longer asks.
        let asked = settings.wrappedValue.chosenOperator?.sources ?? []
        for source in sources where !asked.contains(source) { await SavedAnswers.remove(source, now: now, files: files) }
        await send(.roundEnded(queue: queue, result, wake: wake))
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

  /// A tick at each minute of the clock, from the start: the countdown, the half-hours, when the schedule moves on, and
  /// ten minutes before each, when an outage is warned of. Kyiv's clocks are whole hours off UTC, so their minutes are
  /// UTC's.
  private func ticks() -> Effect<Action> {
    .run { send in
      while true {
        let past = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
        try await clock.sleep(for: .seconds(60 - past))
        await send(.tick)
      }
    }
    .cancellable(id: CancelID.ticks, cancelInFlight: true)
  }

  private func powerEvents() -> Effect<Action> {
    .run { send in
      for await event in system.powerEvents() {
        await send(.powerChanged(event))
      }
    }
    .cancellable(id: CancelID.power, cancelInFlight: true)
  }

  /// The clock moved: the time the views and the notch read, whether the Mac reads Kyiv's time, and the warning before
  /// an outage, once for each: a flash, a notification, as the settings say.
  private func clockMoved(_ state: inout State) -> Effect<Action> {
    state.now = now
    state.readsKyivTime = state.now.readsKyivTime(in: timeZone)
    guard let outage = state.upcomingOutage, outage.period.start != state.settings.warnedOutage else { return .none }
    state.$settings.withLock { $0.warnedOutage = outage.period.start }
    if state.settings.showsInNotch { state.flashes += 1 }
    guard state.settings.notifies, let queue = state.queue, let scheme = state.chosenOperator?.queues else { return .none }
    let (start, end) = (outage.period.start.kyivClock(), outage.period.end.kyivEnd(seenAt: state.now))
    // The yellow before it may bring it forward.
    let title = if state.settings.showsPossibleOutages, let possibly = outage.possibly {
      String(localized: "No power from \(start) to \(end), possibly from \(possibly.kyivClock())", bundle: .module)
    } else {
      String(localized: "No power from \(start) to \(end)", bundle: .module)
    }
    let queueName = String(localized: scheme.name(queue))
    let message = state.readsKyivTime ? queueName : String(localized: "\(queueName), Kyiv time", bundle: .module)
    return .run { _ in await notifications.post(Self.warningID, title, message, []) }
  }
}
