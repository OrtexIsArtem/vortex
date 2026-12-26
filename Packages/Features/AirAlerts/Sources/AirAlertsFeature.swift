import ComposableArchitecture
import Foundation
import os
import VortexCore
import VortexPlatform

/// Air-raid alerts across Ukraine: a map by raion and the status of the person's area, from the official Ukraine
/// Alarm data through siren.pp.ua. Stale or missing data never reads as "no alert".
@Reducer
struct AirAlertsFeature: Sendable {
  static let id: FeatureID = "airalerts"
  static let alertsURL = URL(string: "https://siren.pp.ua/api/v3/alerts")!
  static let regionsURL = URL(string: "https://siren.pp.ua/api/v3/regions")!
  static let sirenURL = URL(string: "https://siren.pp.ua/")!
  static let mapDataURL = URL(string: "https://data.humdata.org/dataset/cod-ab-ukr")!
  static let startNotification = "airalerts.start"
  static let endNotification = "airalerts.end"
  static let noDataNotification = "airalerts.nodata"
  /// The notch's flash at the all clear.
  static let allClear = ColorValue(hex: 0x34C759)

  /// The region list the last weekly check brought, which replaces the bundled one.
  static var regionsFile: URL {
    DataFolder.url.appending(path: "AirAlerts/regions.json")
  }

  @ObservableState
  struct State: Equatable {
    @Shared(.airAlertsSettings) var settings
    @Shared(.airAlertsRegionsCheck) var regionsCheck
    @Shared(.notchIndicators) var indicators
    /// What macOS says about Notifications, read by the shell: the settings row.
    @SharedReader(.permissionStatuses) var permissionStatuses
    /// The official region tree and the map, read once off the main thread.
    var regions: RegionTree?
    var map: UkraineMap?
    /// The feature runs, see `FeatureModule.setEnabled`.
    var isEnabled = false
    /// The feature's views on screen: the tab, the widgets on Home, the settings.
    var viewsOnScreen = 0
    /// The requests whose time came while nothing showed the alerts: they go once something does, and no other moves.
    var waiting: [Action] = []
    /// The alerts shown: siren.pp.ua's last good answer. Nil until the first, as snapshots are never saved.
    var snapshot: Snapshot?
    var freshness = Freshness()
    /// How fresh the snapshot is now; delayed at best while it has an air alert on a region the tree lacks, see `reread`.
    var reading = Freshness.Reading.noData
    /// siren.pp.ua's last full answer: a 304 says it still holds.
    var answer: Answer?
    /// Failed requests in a row, which lengthen the wait.
    var failures = 0
    /// When siren.pp.ua last gave a good answer, on the wall clock, or was asked again after a pause: the start, a wake,
    /// the alerts showing again. How long it isn't answering counts from there.
    var heardAt: Date?
    /// siren.pp.ua's last answer since then wasn't good, or none came: it isn't answering.
    var isSilent = false
    /// Its last request found the Mac with no connection: the tab and the notification say so, not that it isn't
    /// answering.
    var isOffline = false
    /// The data is gone because siren.pp.ua isn't answering, and a notification said so: not again until live data.
    var toldNoData = false
    /// When the data shown was taken, on the wall clock: the last good answer's receipt less its snapshot's age. "Updated
    /// 4 s ago".
    var updatedAt: Date?
    /// The time alerts are measured against: how long each has run, and which ran for a day.
    var now = Date.distantPast
    /// What the person's place has heard: the alerts seen over it, the ends posted, and the alarm's level.
    var news = News()
    /// When the region list was last asked for, on `elapsedTime`: an alert on an unknown region asks at most hourly.
    var regionsAskedAt: Duration?
    /// The notch: an alarm for each start over the area that alarms, in its level's colour, a green flash for each
    /// end. The numbers outlive a run: the notch counts only growth.
    var alarms = 0
    var endFlashes = 0
    /// What the picker searches for.
    var query = ""

    init() {}

    /// How long siren.pp.ua hasn't answered at `date`, once that's 30 s or more; nil before, and while its last answer
    /// was good.
    func silence(at date: Date) -> Duration? {
      guard isSilent, let heardAt else { return nil }
      let silence = Duration.since(heardAt, now: date)
      return silence >= Polling.silentAfter ? silence : nil
    }

    /// The person's area, a hromada, a raion or an oblast; nil until they choose one.
    var area: Region? {
      settings.area.flatMap { regions?.regions[$0] }
    }

    /// The saved place isn't in the region tree, as after a renumbering: nothing over it can be told, and the person
    /// chooses it again.
    var areaIsGone: Bool {
      guard let id = settings.area, let regions else { return false }
      return regions.regions[id] == nil
    }

    var areaStatus: PlaceStatus? {
      guard let area, let regions else { return nil }
      guard let snapshot else { return .unknown }
      return snapshot.status(of: area.id, in: regions, reading: reading, at: now)
    }

    /// What each map shape shows.
    var areas: [String: AreaState] {
      guard let map, let regions else { return [:] }
      return map.areas(snapshot, tree: regions, reading: reading, at: now)
    }

    /// The map's shapes in the oblast of the person's place, itself for an oblast, which every map outlines in white;
    /// none before one is chosen.
    var ownOblast: Set<String> {
      guard let area, let map, let regions else { return [] }
      return map.oblast(of: area.id, in: regions)
    }

    /// The picker's results.
    var results: [Region] {
      regions?.places(matching: query) ?? []
    }

    /// Whether anything shows the alerts: one of the feature's views on screen, or the notch or notifications, which show
    /// an area's. siren.pp.ua is asked only while something does.
    var isShown: Bool {
      viewsOnScreen > 0 || area != nil && (settings.showsInNotch || settings.notifies)
    }

    /// The megaphone in the level's colour and how long the alert over the area has run, while the switch is on. The
    /// alert as last known, from live or late data, holds through Delayed and No data, which never clear it; No data, or
    /// data that shows it no more, has a question mark in its time's place; late data without one shows a grey question
    /// mark, never "no alert". So does a saved area the tree no longer has, while the notch or notifications would tell
    /// about it.
    var indicator: NotchIndicator? {
      guard isEnabled else { return nil }
      if areaIsGone {
        guard settings.showsInNotch || settings.notifies else { return nil }
        // The flash keeps its number, so the notch doesn't flash when the area's indicator comes back.
        return NotchIndicator(leading: [.symbol("megaphone")], trailing: [.text("?")], priority: .danger, flash: endFlashes)
      }
      guard settings.showsInNotch, area != nil else { return nil }
      let alert = notchAlert
      var items: (leading: [NotchIndicator.Item], trailing: [NotchIndicator.Item]) = ([], [])
      if let alert, areaStatus?.air.level != nil {
        items = ([.symbol("megaphone.fill")], [.text(Duration.since(alert.since, now: now).alertText)])
      } else if reading != .live {
        items = ([.symbol(alert == nil ? "megaphone" : "megaphone.fill")], [.text("?")])
      }
      return NotchIndicator(
        leading: items.leading,
        trailing: items.trailing,
        priority: .danger,
        flash: endFlashes,
        flashColor: news.alarmLevel?.colorValue ?? AirAlertsFeature.allClear,
        alarm: news.alarmLevel == nil ? nil : alarms,
        tint: alert?.level.colorValue
      )
    }

    /// The alert over the place the notch shows: what was seen and not ended by live data, as the place's status reads
    /// it, at its level since the earliest at that level; a part's alert of a day is background there too.
    private var notchAlert: (level: AirLevel, since: Date)? {
      guard let seen = news.seen, let area, let regions else { return nil }
      let status = Snapshot(alerts: seen).status(of: area.id, in: regions, reading: .live, at: now)
      guard let level = status.air.level, let since = status.since else { return nil }
      return (level, since)
    }
  }

  enum Action: Equatable, Sendable {
    case start
    case stop
    case loaded(RegionTree, UkraineMap)
    case poll
    case answered(Outcome)
    case refreshRegions
    case regionsAnswered(Outcome)
    /// A full region list as read off the main thread; nil when it doesn't read or doesn't hold together.
    case regionsRead(RegionTree?, InternetResponse)
    /// The data has aged past an edge of its freshness.
    case reread
    /// The clock moved on: at each minute.
    case tick
    case powerChanged(PowerEvent)
    /// One of the feature's views came on screen, or left it.
    case viewShown
    case viewHidden
    case queryChanged(String)
    /// The picker closed, a place picked or not: its search starts empty the next time it opens.
    case pickerClosed
    case areaChosen(RegionID)
    case notchToggled(Bool)
    case notificationsToggled(Bool)
    case cityNamesToggled(Bool)
    case linkTapped(URL)
    case settingsShown
    /// "Turn on" in the Notifications row: the shell's page.
    case turnOnTapped(Permission)
    case restartTapped
  }

  @Dependency(\.continuousClock) var clock
  @Dependency(\.date.now) var now
  @Dependency(\.elapsedTime) var elapsedTime
  @Dependency(\.fileClient) var files
  @Dependency(\.internetClient) var internet
  @Dependency(\.notificationClient) var notifications
  @Dependency(\.permissionPage) var permissionPage
  @Dependency(\.permissionsClient) var permissions
  @Dependency(\.systemClient) var system
  @Dependency(\.withRandomNumberGenerator) var random

  private enum CancelID: CaseIterable {
    case load, poll, regions, reread, ticks, power
  }

  init() {}

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .start:
        guard !state.isEnabled else { return .none }
        state.isEnabled = true
        state.now = now
        askedAgain(&state)
        return .merge(
          // The tree and the map: siren.pp.ua is asked once they are read (`.loaded`).
          load(state),
          // A siren.pp.ua that never answers is silent 30 s after the start, as after its last good answer.
          after(Polling.silentAfter + .milliseconds(1), .reread, id: .reread),
          after(regionsDue(state), .refreshRegions, id: .regions),
          powerEvents(),
          ticks()
        )

      case .stop:
        // Nothing a run learned outlives it, so the next start shows No data: only what isn't the run's carries over.
        var stopped = State()
        stopped.regions = state.regions
        stopped.map = state.map
        stopped.alarms = state.alarms
        stopped.endFlashes = state.endFlashes
        stopped.query = state.query
        stopped.viewsOnScreen = state.viewsOnScreen
        state = stopped
        return .merge(CancelID.allCases.map { .cancel(id: $0) })

      case let .loaded(regions, map):
        // A weekly list that came in while the saved one was read is newer: it stays.
        state.regions = state.regions ?? regions
        state.map = map
        // The first answer counts only with the tree, which tells what is over the area: asked now.
        return .send(.poll)

      case .poll:
        guard state.isEnabled else { return .none }
        guard state.isShown else { return whenShown(.poll, &state) }
        let headers = state.answer?.validator.map { ["If-None-Match": $0] } ?? [:]
        return fetch(InternetRequest(url: Self.alertsURL, headers: headers, maxBytes: 1_000_000), id: .poll) {
          .answered($0)
        }

      case let .answered(outcome):
        guard state.isEnabled else { return .none }
        return answered(outcome, &state)

      case .refreshRegions:
        guard state.isEnabled else { return .none }
        guard state.isShown else { return whenShown(.refreshRegions, &state) }
        state.regionsAskedAt = elapsedTime()
        let headers = state.regionsCheck?.etag.map { ["If-None-Match": $0] } ?? [:]
        return fetch(InternetRequest(url: Self.regionsURL, headers: headers, maxBytes: 2_000_000), id: .regions) {
          .regionsAnswered($0)
        }

      case let .regionsAnswered(outcome):
        guard state.isEnabled else { return .none }
        return regionsAnswered(outcome, &state)

      case let .regionsRead(tree, response):
        guard state.isEnabled else { return .none }
        guard let tree else { return after(Polling.regionsRetry, .refreshRegions, id: .regions) }
        state.regions = tree
        return .merge(
          // The alerts shown are read anew at once: they may name regions this list has and the last one lacked, or the
          // other way round.
          reread(at: elapsedTime(), &state),
          postNews(&state),
          .run { [check = state.$regionsCheck] _ in
            try await files.write(response.body, Self.regionsFile)
            // Kept only with the list it speaks for: a 304 to its ETag would keep an older one for good.
            check.withLock { $0 = RegionsCheck(etag: response.header("ETag"), checkedAt: now) }
          } catch: { error, _ in
            logger.error("Saving the region list failed: \(error, privacy: .public)")
          },
          after(Polling.regionsEvery, .refreshRegions, id: .regions)
        )

      case .reread:
        guard state.isEnabled else { return .none }
        state.now = now
        return reread(at: elapsedTime(), &state)

      case .tick:
        state.now = now
        return .none

      case .powerChanged(.willSleep):
        // Asleep, nothing is asked. siren.pp.ua's loop stops until the wake; the region list's check keeps its time, as
        // the data ages on, on the clock that counts sleep.
        return .cancel(id: CancelID.poll)

      case .powerChanged(.didWake):
        guard state.isEnabled else { return .none }
        state.freshness.woke()
        state.now = now
        askedAgain(&state)
        // The sleep stopped siren.pp.ua's loop: it is asked again shortly after the wake.
        return .merge(reread(at: elapsedTime(), &state), after(Polling.afterWake, .poll, id: .poll))

      case .viewShown:
        state.viewsOnScreen += 1
        return .none

      case .viewHidden:
        state.viewsOnScreen -= 1
        return .none

      case let .queryChanged(query):
        state.query = query
        return .none

      case .pickerClosed:
        state.query = ""
        return .none

      case let .areaChosen(id):
        state.$settings.withLock { $0.area = id }
        // Another area's alerts are no news: what shows now is only what is seen.
        state.news = News()
        return postNews(&state)

      case let .notchToggled(isOn):
        state.$settings.withLock { $0.showsInNotch = isOn }
        return .none

      case let .notificationsToggled(isOn):
        state.$settings.withLock { $0.notifies = isOn }
        guard isOn, state.permissionStatuses[.notifications]?.isOn != true else { return .none }
        return .run { _ in await permissionPage.open(.notifications) }

      case let .cityNamesToggled(isOn):
        state.$settings.withLock { $0.showsCityNames = isOn }
        return .none

      case let .linkTapped(url):
        return .run { _ in await files.open(url) }

      case .settingsShown:
        // The Notifications row shows what macOS says now.
        return .run { _ in await permissions.refresh() }

      case let .turnOnTapped(permission):
        return .run { _ in await permissionPage.open(permission) }

      case .restartTapped:
        return .run { _ in await system.relaunch() }
      }
    }
    .onChange(of: \.indicator) { _, indicator in
      Reduce { state, _ in
        state.$indicators.withLock { $0[Self.id] = indicator }
        return .none
      }
    }
    .onChange(of: \.isShown) { _, isShown in
      Reduce { state, _ in
        // Something shows the alerts again: the requests that came due meanwhile go at once.
        guard isShown else { return .none }
        askedAgain(&state)
        let waiting = state.waiting
        state.waiting = []
        return .merge(waiting.map { .send($0) })
      }
    }
  }

  // MARK: - Answers

  /// siren.pp.ua's answer: a full one or a 304 that tells its snapshot's age is good, unless that snapshot was taken
  /// before the one shown; the rest count as failures. The next request comes 10–12 s later, after a doubled wait for
  /// each failure in a row, after a 429's Retry-After, or never after a refusal.
  private func answered(_ outcome: Outcome, _ state: inout State) -> Effect<Action> {
    let instant = elapsedTime()
    state.now = now
    var age: Duration?
    var regions: Effect<Action> = .none
    switch outcome {
    case let .answer(response) where isOlderThanShown(response, at: instant, state):
      break
    case let .answer(response) where response.status == 200:
      if let snapshot = try? Snapshot(siren: response.body) {
        state.answer = Answer(validator: response.header("ETag"), snapshot: snapshot)
        age = Polling.snapshotAge(response)
        regions = askForRegions(ifUnknownIn: snapshot, at: instant, state)
      }
    case let .answer(response) where response.status == 304 && state.answer != nil:
      age = Polling.snapshotAge(response)
    case .answer, .refused, .offline, .failed:
      break
    }
    state.isOffline = outcome == .offline
    if let age {
      state.failures = 0
      if age <= Freshness.oldestLiveSnapshot {
        state.heardAt = now
        state.isSilent = false
      } else {
        state.isSilent = true
      }
    } else {
      state.failures += 1
      state.isSilent = true
    }

    // A failure changes nothing on screen: the data just ages, and the read at its next edge stays.
    var effects = [regions, noDataNews(&state)]
    if let age, let answer = state.answer {
      effects.append(show(answer.snapshot, at: instant, snapshotAge: age, &state))
    }
    if let wait = next(after: outcome, failures: state.failures) {
      // Up to 2 s more after a good answer, so Macs don't ask in step.
      let jitter = age == nil ? .zero : random { Duration.milliseconds(Int.random(in: Polling.jitterMilliseconds, using: &$0)) }
      effects.append(after(wait + jitter, .poll, id: .poll))
    }
    return .merge(effects)
  }

  /// Whether siren.pp.ua's answer tells a snapshot taken before the one shown: it never replaces it.
  private func isOlderThanShown(_ response: InternetResponse, at instant: Duration, _ state: State) -> Bool {
    guard let age = Polling.snapshotAge(response) else { return false }
    return state.freshness.isOlder(at: instant, snapshotAge: age)
  }

  /// siren.pp.ua names a region the tree doesn't know, as after a renumbering: the list is asked for at once, at most
  /// once an hour.
  private func askForRegions(ifUnknownIn snapshot: Snapshot, at instant: Duration, _ state: State) -> Effect<Action> {
    guard let tree = state.regions, snapshot.alerts.contains(where: { tree.regions[$0.region] == nil }),
          state.regionsAskedAt.map({ instant - $0 >= Polling.regionsRetry }) ?? true
    else { return .none }
    return .send(.refreshRegions)
  }

  /// The weekly region list: a full one is read off the main thread, as the bundled one is, and replaces it on screen
  /// and on disk (`.regionsRead`); a 304 says it holds. A failed try, or a list that doesn't hold together, comes again
  /// an hour later.
  private func regionsAnswered(_ outcome: Outcome, _ state: inout State) -> Effect<Action> {
    let checked = now
    switch outcome {
    case let .answer(response) where response.status == 200:
      return .run { send in await send(.regionsRead(try? RegionTree(json: response.body), response)) }
    case let .answer(response) where response.status == 304:
      state.$regionsCheck.withLock { $0?.checkedAt = checked }
      return after(Polling.regionsEvery, .refreshRegions, id: .regions)
    case .refused:
      return .none
    case .answer, .offline, .failed:
      break
    }
    return after(Polling.regionsRetry, .refreshRegions, id: .regions)
  }

  /// The wait before siren.pp.ua is asked again: 10 s after a good answer, which leaves no failure in a row, doubled for
  /// each failure up to a minute; after a 429, its Retry-After or else that minute, never less than the back-off; nil
  /// after a refusal, which stops its loop.
  private func next(after outcome: Outcome, failures: Int) -> Duration? {
    let backOff = Polling.wait(failures: failures)
    switch outcome {
    case .refused: return nil
    case let .answer(response) where response.status == 429: return max(response.retryAfter(now: now) ?? Polling.longestWait, backOff)
    case .answer, .offline, .failed: return backOff
    }
  }

  // MARK: - What shows

  /// A good answer goes on screen: its alerts, its freshness, and its news over the area.
  private func show(_ snapshot: Snapshot, at instant: Duration, snapshotAge: Duration, _ state: inout State) -> Effect<Action> {
    state.snapshot = snapshot
    state.freshness.answered(at: instant, snapshotAge: snapshotAge)
    state.updatedAt = now.addingTimeInterval(-(snapshotAge / .seconds(1)))
    return .merge(reread(at: instant, &state), postNews(&state))
  }

  /// The reading as the data's age gives it, read again just past its next edge. Without one, a read already waiting
  /// stays: the start's, which tells when siren.pp.ua that never answered has been silent for 30 s. Live data with an air
  /// alert on a region the tree lacks reads as delayed until the tree has it: that alert may be over any place, so such
  /// data may tell an alert, never that there is none or that one has ended.
  private func reread(at instant: Duration, _ state: inout State) -> Effect<Action> {
    state.reading = state.freshness.reading(at: instant)
    if state.reading == .live, let regions = state.regions, state.snapshot?.hasUnknownRegion(in: regions) == true {
      state.reading = .delayed
    }
    let told = noDataNews(&state)
    guard let wait = state.freshness.untilChange(at: instant) else { return told }
    return .merge(told, after(wait, .reread, id: .reread))
  }

  /// A notification when the data is gone because siren.pp.ua isn't answering, or because the Mac is offline: once, not
  /// again until live data. Never when the data is gone only as nothing shows the alerts, so nothing asks for them.
  private func noDataNews(_ state: inout State) -> Effect<Action> {
    if state.reading == .live { state.toldNoData = false }
    guard state.reading == .noData, !state.toldNoData, state.isShown, state.silence(at: now) != nil else { return .none }
    state.toldNoData = true
    let body = state.isOffline
      ? String(localized: "No internet", bundle: .module)
      : String(localized: "siren.pp.ua isn't answering", bundle: .module)
    return post(Self.noDataNotification, String(localized: "No alert data", bundle: .module), body, state)
  }

  /// The place's news (`News`) from the alerts shown: a start alarms the notch, when it says so, and is posted at the
  /// level the place's status shows, or over a part at the strongest level that started and where, a part at that level
  /// first; the all clear flashes the notch green and is posted.
  private func postNews(_ state: inout State) -> Effect<Action> {
    guard let area = state.area, let regions = state.regions, let snapshot = state.snapshot else { return .none }
    let (reading, now) = (state.reading, state.now)
    switch state.news.read(snapshot, reading: reading, place: area.id, in: regions, at: now) {
    case nil:
      return .none
    case let .start(started, alarms)?:
      if alarms { state.alarms += 1 }
      guard let air = state.areaStatus?.air, let level = air.level else { return .none }
      // Over a part: the strongest level that started and where, the first part at that level and how many more.
      if case .partial = air, let parts = regions.alerted(by: started, at: now) {
        let place = parts.places.shownNames ?? area.shownName
        return post(Self.startNotification, area.kind.partialAlert, "\(parts.level.name) · \(place)", state)
      }
      return post(Self.startNotification, String(localized: "Air alert", bundle: .module), "\(level.name) · \(area.shownName)", state)
    case .end?:
      state.endFlashes += 1
      return post(Self.endNotification, String(localized: "All clear", bundle: .module), area.shownName, state)
    }
  }

  private func post(_ id: String, _ title: String, _ body: String, _ state: State) -> Effect<Action> {
    guard state.settings.notifies else { return .none }
    return .run { _ in await notifications.post(id, title, body, []) }
  }

  /// siren.pp.ua is asked from now on, at the start or after a pause, a sleep or nothing showing the alerts: how long it
  /// isn't answering counts from now, not from before the pause.
  private func askedAgain(_ state: inout State) {
    state.heardAt = now
    state.isSilent = false
    state.isOffline = false
  }

  /// Nothing shows the alerts: the request waits until something does, and no other moves meanwhile.
  private func whenShown(_ action: Action, _ state: inout State) -> Effect<Action> {
    if !state.waiting.contains(action) { state.waiting.append(action) }
    return .none
  }

  // MARK: - Effects

  /// Sends the request and reports how it ended.
  private func fetch(
    _ request: InternetRequest,
    id: CancelID,
    then answer: @escaping @Sendable (Outcome) -> Action
  ) -> Effect<Action> {
    .run { send in
      let outcome: Outcome
      do {
        outcome = .answer(try await internet.get(Self.id, request))
      } catch {
        outcome = Outcome(error)
      }
      await send(answer(outcome))
    }
    .cancellable(id: id, cancelInFlight: true)
  }

  private func after(_ wait: Duration, _ action: Action, id: CancelID) -> Effect<Action> {
    .run { send in
      try await clock.sleep(for: wait)
      await send(action)
    }
    .cancellable(id: id, cancelInFlight: true)
  }

  /// The region list the last weekly check saved, or else the bundled one, and the map; a run that follows another keeps
  /// those it read.
  private func load(_ state: State) -> Effect<Action> {
    if let regions = state.regions, let map = state.map { return .send(.loaded(regions, map)) }
    return .run { send in
      let saved = try? await files.read(Self.regionsFile)
      let tree = try saved.flatMap { try? RegionTree(json: $0) } ?? RegionTree.bundled()
      await send(.loaded(tree, try UkraineMap.bundled()))
    } catch: { error, _ in
      logger.error("Reading the regions and the map failed: \(error, privacy: .public)")
    }
    .cancellable(id: CancelID.load, cancelInFlight: true)
  }

  /// How long until the region list is a week old; at once when it was never checked.
  private func regionsDue(_ state: State) -> Duration {
    guard let checked = state.regionsCheck?.checkedAt else { return .zero }
    let left = checked.addingTimeInterval(Double(Polling.regionsEvery.components.seconds)).timeIntervalSince(now)
    return .seconds(max(left, 0))
  }

  private func powerEvents() -> Effect<Action> {
    .run { send in
      for await event in system.powerEvents() {
        await send(.powerChanged(event))
      }
    }
    .cancellable(id: CancelID.power, cancelInFlight: true)
  }

  /// Durations and the notch's elapsed time move on every minute.
  private func ticks() -> Effect<Action> {
    .run { send in
      for await _ in clock.timer(interval: .seconds(60)) {
        await send(.tick)
      }
    }
    .cancellable(id: CancelID.ticks, cancelInFlight: true)
  }
}

extension DependencyValues {
  /// Time on a clock that keeps counting while the Mac sleeps, from a start of its own: what `Freshness` measures. Live,
  /// the continuous clock; a test gives its test clock's.
  var elapsedTime: @Sendable () -> Duration {
    get { self[ElapsedTimeKey.self] }
    set { self[ElapsedTimeKey.self] = newValue }
  }
}

private enum ElapsedTimeKey: DependencyKey {
  static let liveValue: @Sendable () -> Duration = {
    let start = ContinuousClock.now
    return { start.duration(to: .now) }
  }()

  static let testValue: @Sendable () -> Duration = unimplemented("elapsedTime", placeholder: .zero)
}

private let logger = Logger(subsystem: "io.github.ortexisartem.vortex", category: "airalerts")
