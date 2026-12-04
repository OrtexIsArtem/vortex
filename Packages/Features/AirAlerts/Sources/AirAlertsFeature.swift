import ComposableArchitecture
import Foundation
import os
import VortexCore
import VortexPlatform

/// Air-raid alerts across Ukraine: a map by raion and the status of the person's hromada, from the official Ukraine
/// Alarm data through siren.pp.ua, or through alerts.in.ua with the person's token while siren.pp.ua is stale. Stale or
/// missing data never reads as "no alert".
@Reducer
struct AirAlertsFeature: Sendable {
  static let id: FeatureID = "airalerts"
  /// Whether the fallback ships: false until the owner has checked alerts.in.ua live with his token (decision 12).
  static let fallbackIsReleased = false

  static let alertsURL = URL(string: "https://siren.pp.ua/api/v3/alerts")!
  static let regionsURL = URL(string: "https://siren.pp.ua/api/v3/regions")!
  static let fallbackURL = URL(string: "https://api.alerts.in.ua/v1/alerts/active.json")!
  /// alerts.in.ua's smallest answer, 27 letters: whether the token works.
  static let tokenCheckURL = URL(string: "https://api.alerts.in.ua/v1/iot/active_air_raid_alerts_by_oblast.json")!
  static let sirenURL = URL(string: "https://siren.pp.ua/")!
  static let mapDataURL = URL(string: "https://data.humdata.org/dataset/cod-ab-ukr")!
  static let tokenRequestURL = URL(string: "https://alerts.in.ua/api-request")!
  static let tokenService = "io.github.ortexisartem.vortex.airalerts"
  static let tokenAccount = "alerts.in.ua"
  static let startNotification = "airalerts.start"
  static let endNotification = "airalerts.end"
  static let noDataNotification = "airalerts.nodata"
  /// The notch's flash at the all clear.
  static let allClear = ColorValue(hex: 0x34C759)

  /// Whether alerts.in.ua is offered: always in a debug build, so it can be checked; in a release once it is released.
  static var offersFallback: Bool {
    #if DEBUG
      true
    #else
      fallbackIsReleased
    #endif
  }

  /// The region list the last weekly check brought, which replaces the bundled one.
  static var regionsFile: URL {
    DataFolder.url.appending(path: "AirAlerts/regions.json")
  }

  /// The hosts the feature reaches: siren.pp.ua, and alerts.in.ua while it is offered.
  static func internetAccess(withFallback: Bool) -> InternetAccess {
    let fallback = InternetAccess.Host(
      name: "api.alerts.in.ua",
      note: LocalizedStringResource(
        "only if you add your alerts.in.ua token: every 15 min to check it, every 20 s while siren.pp.ua is down",
        bundle: .atURL(Bundle.module.bundleURL)
      )
    )
    return InternetAccess(
      hosts: [InternetAccess.Host(name: "siren.pp.ua")] + (withFallback ? [fallback] : []),
      reason: LocalizedStringResource("Checks for alerts every 10 seconds, and the list of regions once a week.", bundle: .atURL(Bundle.module.bundleURL))
    )
  }

  /// What Erase Data takes: the token too, while alerts.in.ua is offered.
  static func keeps(withFallback: Bool) -> LocalizedStringResource {
    withFallback
      ? LocalizedStringResource("Your area, the switches, the latest list of regions, and your alerts.in.ua token if you added one.", bundle: .atURL(Bundle.module.bundleURL))
      : LocalizedStringResource("Your area, the switches and the latest list of regions.", bundle: .atURL(Bundle.module.bundleURL))
  }

  /// Said before Erase Data while alerts.in.ua is offered: the token leaves the keychain.
  static func eraseNote(withFallback: Bool) -> LocalizedStringResource? {
    withFallback ? LocalizedStringResource("Your alerts.in.ua token leaves the keychain.", bundle: .atURL(Bundle.module.bundleURL)) : nil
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
    var isRunning = false
    /// The feature's views on screen: the tab, the widgets on Home, the settings.
    var viewsOnScreen = 0
    /// The requests whose time came while nothing showed the alerts: they go once something does, and no other moves.
    var waiting: [Action] = []
    /// The alerts shown: the last good answer of the source in use. Nil until the first, as snapshots are never saved.
    var snapshot: Snapshot?
    /// The source whose answer that was, which the tab's footer names: right after a switch, the other one's data
    /// still shows.
    var shownSource = SourceSwitch.Source.primary
    var freshness = Freshness()
    /// How fresh the snapshot is now.
    var reading = Freshness.Reading.noData
    var sources = SourceSwitch(startedAt: .zero)
    /// siren.pp.ua's and alerts.in.ua's last full answers: a 304 says they still hold.
    var primary: Answer?
    var fallback: Answer?
    /// Failed requests in a row, which lengthen the wait.
    var primaryFailures = 0
    var fallbackFailures = 0
    /// When siren.pp.ua last gave a good answer, on the wall clock, or was asked again after a pause: the start, a wake,
    /// the alerts showing again. How long it isn't answering counts from there.
    var primaryHeardAt: Date?
    /// siren.pp.ua's last answer since then wasn't good, or none came: it isn't answering.
    var primaryIsSilent = false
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
    /// The person's alerts.in.ua token, read from the keychain once per start; nil without one.
    var token: String?
    var tokenProblem: TokenProblem?
    /// The air alerts over the person's place or a part of it, of any age, as the data last saw them: what its news
    /// weighs and the notch shows. Live data tells them all; late data only adds to them, so only live data ends an
    /// alert. Nil before the first answer.
    var seen: Set<Alert>?
    /// The alerts whose end the all clear posted, until their region carries one at their level or higher again: one
    /// back with the same start, as after a gap in the data, is a start again while the card shows it, so no all clear
    /// stands while its alert is on.
    var cleared: Set<Alert> = []
    /// The source changed since the last answer shown: the next one only adds to what is seen, and weighs presence
    /// alone.
    var switchedSource = false
    /// When the region list was last asked for, on `elapsedTime`: an alert on an unknown region asks at most hourly.
    var regionsAskedAt: Duration?
    /// The notch: an alarm for each start over the hromada, in its level's colour, a green flash for each end. The
    /// numbers outlive a run: the notch counts only growth.
    var alarms = 0
    var alarmLevel: AirLevel?
    var endFlashes = 0
    /// Debug builds: alerts.in.ua whatever siren.pp.ua does, to check it with a token.
    var forcesFallback = false
    /// `AirAlertsFeature.offersFallback`, kept here so tests can try a release that doesn't offer it.
    var offersFallback = AirAlertsFeature.offersFallback
    /// What the hromada picker searches for.
    var query = ""

    enum TokenProblem: Equatable, Sendable {
      /// The keychain gave no answer, as when the person refused its prompt after an update: "Try again".
      case unreadable
      /// alerts.in.ua answered 401 or 403: the token is sent no more.
      case refused
    }

    /// What the tab adds to "siren.pp.ua hasn't answered for 45 s", or says instead.
    enum Outage: Equatable, Sendable {
      /// The Mac has no connection: "No internet" alone, as no source is to blame and no token would help.
      case offline
      /// alerts.in.ua stands in, and its data shows.
      case fallbackServes
      /// alerts.in.ua can't: its token was refused, or couldn't be read.
      case fallbackUnavailable
      /// A token would let alerts.in.ua stand in: "Add a token".
      case addToken
      /// Nothing: alerts.in.ua isn't offered, or none of its data shows, as before its first answer.
      case alone
    }

    init() {}

    /// How long siren.pp.ua hasn't answered at `date`, once that's 30 s or more, as when alerts.in.ua takes over; nil
    /// before, and while its last answer was good.
    func primarySilence(at date: Date) -> Duration? {
      guard primaryIsSilent, let primaryHeardAt else { return nil }
      let silence = Duration.since(primaryHeardAt, now: date)
      return silence >= SourceSwitch.staleAfter ? silence : nil
    }

    /// What stands in for siren.pp.ua while it isn't answering, or would; or that the Mac is offline. That alerts.in.ua
    /// does is said only while its data shows, as the footer names it: right after the switch, siren.pp.ua's still shows.
    var outage: Outage {
      if isOffline { return .offline }
      if source == .fallback, shownSource == .fallback, reading != .noData { return .fallbackServes }
      guard offersFallback else { return .alone }
      if tokenProblem != nil { return .fallbackUnavailable }
      return token == nil ? .addToken : .alone
    }

    /// The person's place, a hromada, a raion or an oblast; nil until they choose one.
    var hromada: Region? {
      settings.hromada.flatMap { regions?.regions[$0] }
    }

    /// The saved place isn't in the region tree, as after a renumbering: nothing over it can be told, and the person
    /// chooses it again.
    var hromadaIsGone: Bool {
      guard let id = settings.hromada, let regions else { return false }
      return regions.regions[id] == nil
    }

    var hromadaStatus: PlaceStatus? {
      guard let hromada, let regions else { return nil }
      guard let snapshot else { return .unknown }
      return snapshot.status(of: hromada.id, in: regions, reading: reading, at: now)
    }

    /// What each map shape shows.
    var areas: [String: AreaState] {
      guard let map, let regions else { return [:] }
      return map.areas(snapshot, tree: regions, reading: reading, at: now)
    }

    /// The map's shapes in the oblast of the person's place, itself for an oblast, which every map outlines in white;
    /// none before one is chosen.
    var ownOblast: Set<String> {
      guard let hromada, let map, let regions else { return [] }
      return map.oblast(of: hromada.id, in: regions)
    }

    /// The picker's results.
    var results: [Region] {
      regions?.places(matching: query) ?? []
    }

    var hasUsableToken: Bool {
      offersFallback && token != nil && tokenProblem != .refused
    }

    /// Whether anything shows the alerts: one of the feature's views on screen, or the notch or notifications, which show
    /// a hromada's. The sources are asked only while something does.
    var isShown: Bool {
      viewsOnScreen > 0 || hromada != nil && (settings.showsInNotch || settings.notifies)
    }

    /// Where the alerts come from now.
    var source: SourceSwitch.Source {
      forcesFallback && hasUsableToken ? .fallback : sources.source
    }

    /// The megaphone in the level's colour and how long the alert over the hromada has run, while the switch is on. The
    /// alert as last known, from live or late data, holds through Delayed and No data, which never clear it, and No
    /// data adds a question mark; late data without one shows a grey question mark, never "no alert". So does a saved
    /// hromada the tree no longer has, while the notch or notifications would tell about it.
    var indicator: NotchIndicator? {
      guard isRunning else { return nil }
      if hromadaIsGone {
        guard settings.showsInNotch || settings.notifies else { return nil }
        // The flash keeps its number, so the notch doesn't flash when the hromada's indicator comes back.
        return NotchIndicator(leading: [.symbol("megaphone")], trailing: [.text("?")], priority: 25, flash: endFlashes)
      }
      guard settings.showsInNotch, hromada != nil else { return nil }
      let alert = notchAlert
      var items: (leading: [NotchIndicator.Item], trailing: [NotchIndicator.Item]) = ([], [])
      if let alert, reading != .noData {
        items = ([.symbol("megaphone.fill")], [.text(Duration.since(alert.since, now: now).alertText)])
      } else if reading != .live {
        items = ([.symbol(alert == nil ? "megaphone" : "megaphone.fill")], [.text("?")])
      }
      return NotchIndicator(
        leading: items.leading,
        trailing: items.trailing,
        priority: 25,
        flash: endFlashes,
        flashColor: alarmLevel?.colorValue ?? AirAlertsFeature.allClear,
        alarm: alarmLevel == nil ? nil : alarms,
        tint: alert?.level.colorValue
      )
    }

    /// The alert over the place the notch shows: what was seen and not ended by live data, as the place's status reads
    /// it, at its level since the earliest at that level; a part's alert of a day is background there too.
    private var notchAlert: (level: AirLevel, since: Date)? {
      guard let seen, let hromada, let regions else { return nil }
      let status = Snapshot(alerts: seen).status(of: hromada.id, in: regions, reading: .live, at: now)
      guard let level = status.air.level, let since = status.since else { return nil }
      return (level, since)
    }
  }

  enum Action: Equatable, Sendable {
    case start
    case stop
    case loaded(RegionTree, UkraineMap)
    case tokenRead(String?)
    case tokenUnreadable
    case pollPrimary
    case primaryAnswered(Outcome)
    case pollFallback
    case fallbackAnswered(Outcome)
    case checkToken
    case tokenChecked(Outcome)
    case refreshRegions
    case regionsAnswered(Outcome)
    /// A full region list as read off the main thread; nil when it doesn't read or doesn't hold together.
    case regionsRead(RegionTree?, InternetResponse)
    /// The data has aged past an edge of its freshness.
    case reread
    case minute
    case power(PowerEvent)
    /// One of the feature's views came on screen, or left it.
    case viewShown
    case viewHidden
    case queryChanged(String)
    /// The picker closed, a place picked or not: its search starts empty the next time it opens.
    case pickerClosed
    case hromadaChosen(RegionID)
    case notchSwitched(Bool)
    case notificationsSwitched(Bool)
    case cityNamesSwitched(Bool)
    case tokenSaveTapped(String)
    case tokenSaved(String)
    case tokenRemoveTapped
    case tryTokenAgainTapped
    case forceFallbackSwitched(Bool)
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
  @Dependency(\.keychainClient) var keychain
  @Dependency(\.notificationClient) var notifications
  @Dependency(\.permissionPage) var permissionPage
  @Dependency(\.permissionsClient) var permissions
  @Dependency(\.systemClient) var system
  @Dependency(\.withRandomNumberGenerator) var random

  private enum CancelID: CaseIterable {
    case load, token, primary, fallback, tokenCheck, regions, reread, minute, power
  }

  init() {}

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .start:
        guard !state.isRunning else { return .none }
        state.isRunning = true
        state.sources = SourceSwitch(startedAt: elapsedTime())
        state.now = now
        askedAgain(&state)
        return .merge(
          // The tree and the map: siren.pp.ua is asked once they are read (`.loaded`).
          load(state),
          readToken(state),
          // A siren.pp.ua that never answers is stale 30 s after the start, as after its last good answer.
          after(SourceSwitch.staleAfter + .milliseconds(1), .reread, id: .reread),
          after(regionsDue(state), .refreshRegions, id: .regions),
          listenToPower(),
          minuteTicks()
        )

      case .stop:
        // Nothing a run learned outlives it, so the next start shows No data: only what isn't the run's carries over.
        var stopped = State()
        stopped.regions = state.regions
        stopped.map = state.map
        stopped.alarms = state.alarms
        stopped.endFlashes = state.endFlashes
        stopped.forcesFallback = state.forcesFallback
        stopped.offersFallback = state.offersFallback
        stopped.query = state.query
        stopped.viewsOnScreen = state.viewsOnScreen
        state = stopped
        return .merge(CancelID.allCases.map { .cancel(id: $0) })

      case let .loaded(regions, map):
        // A weekly list that came in while the saved one was read is newer: it stays.
        state.regions = state.regions ?? regions
        state.map = map
        // The first answer counts only with the tree, which tells what is over the hromada: asked now.
        return .send(.pollPrimary)

      case let .tokenRead(token):
        let used = use(token: token, &state)
        // Checked in 15 minutes, unless alerts.in.ua stands in already.
        guard token != nil, state.source == .primary else { return used }
        return .merge(used, after(SourceSwitch.standbyCheck, .checkToken, id: .tokenCheck))

      case .tokenUnreadable:
        state.tokenProblem = .unreadable
        return .none

      case .pollPrimary:
        guard state.isRunning else { return .none }
        guard state.isShown else { return whenShown(.pollPrimary, &state) }
        let headers = state.primary?.validator.map { ["If-None-Match": $0] } ?? [:]
        return fetch(InternetRequest(url: Self.alertsURL, headers: headers, maxBytes: 1_000_000), id: .primary) {
          .primaryAnswered($0)
        }

      case let .primaryAnswered(outcome):
        guard state.isRunning else { return .none }
        return primaryAnswered(outcome, &state)

      case .pollFallback:
        guard state.isRunning, state.source == .fallback, let token = state.token else { return .none }
        guard state.isShown else { return whenShown(.pollFallback, &state) }
        var headers = ["Authorization": "Bearer \(token)"]
        headers["If-Modified-Since"] = state.fallback?.validator
        return fetch(InternetRequest(url: Self.fallbackURL, headers: headers, maxBytes: 1_000_000), id: .fallback) {
          .fallbackAnswered($0)
        }

      case let .fallbackAnswered(outcome):
        guard state.isRunning, state.source == .fallback else { return .none }
        return fallbackAnswered(outcome, &state)

      case .checkToken:
        guard state.isRunning, state.source == .primary, state.hasUsableToken, let token = state.token
        else { return .none }
        guard state.isShown else { return whenShown(.checkToken, &state) }
        let request = InternetRequest(url: Self.tokenCheckURL, headers: ["Authorization": "Bearer \(token)"], maxBytes: 10_000)
        return fetch(request, id: .tokenCheck) { .tokenChecked($0) }

      case let .tokenChecked(outcome):
        guard state.isRunning else { return .none }
        switch outcome {
        case .refused:
          return .none
        case let .answer(response) where [401, 403].contains(response.status):
          // A refused token is sent no more: not until another is saved, or the next start.
          state.tokenProblem = .refused
          return .none
        case let .answer(response) where response.status == 429:
          return after(max(SourceSwitch.standbyCheck, response.retryAfter(now: now) ?? .zero), .checkToken, id: .tokenCheck)
        case .answer, .offline, .failed:
          return after(SourceSwitch.standbyCheck, .checkToken, id: .tokenCheck)
        }

      case .refreshRegions:
        guard state.isRunning else { return .none }
        guard state.isShown else { return whenShown(.refreshRegions, &state) }
        state.regionsAskedAt = elapsedTime()
        let headers = state.regionsCheck?.etag.map { ["If-None-Match": $0] } ?? [:]
        return fetch(InternetRequest(url: Self.regionsURL, headers: headers, maxBytes: 2_000_000), id: .regions) {
          .regionsAnswered($0)
        }

      case let .regionsAnswered(outcome):
        guard state.isRunning else { return .none }
        return regionsAnswered(outcome, &state)

      case let .regionsRead(tree, response):
        guard state.isRunning else { return .none }
        guard let tree else { return after(Polling.regionsRetry, .refreshRegions, id: .regions) }
        state.regions = tree
        state.$regionsCheck.withLock { $0 = RegionsCheck(etag: response.header("ETag"), checkedAt: now) }
        return .merge(
          .run { _ in try await files.write(response.body, Self.regionsFile) } catch: { error, _ in
            logger.error("Saving the region list failed: \(error, privacy: .public)")
          },
          after(Polling.regionsEvery, .refreshRegions, id: .regions)
        )

      case .reread:
        guard state.isRunning else { return .none }
        let instant = elapsedTime()
        state.now = now
        let before = state.source
        // Unasked while nothing shows the alerts, siren.pp.ua's silence says nothing.
        if state.isShown { state.sources.update(at: instant, hasToken: state.hasUsableToken) }
        return .merge(reread(at: instant, &state), sourceChanged(from: before, at: instant, &state))

      case .minute:
        state.now = now
        return .none

      case .power(.willSleep):
        // Asleep, nothing is asked. The sources' loops stop until the wake; the token's and the region list's checks
        // keep their times, as the data ages on, on the clock that counts sleep.
        return .merge(.cancel(id: CancelID.primary), .cancel(id: CancelID.fallback))

      case .power(.didWake):
        guard state.isRunning else { return .none }
        state.freshness.woke()
        state.now = now
        askedAgain(&state)
        return .merge(reread(at: elapsedTime(), &state), resume(after: Polling.afterWake, state))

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

      case let .hromadaChosen(id):
        state.$settings.withLock { $0.hromada = id }
        // Another hromada's alerts are no news: what shows now is only what is seen.
        state.seen = nil
        state.alarmLevel = nil
        state.cleared = []
        return news(&state)

      case let .notchSwitched(isOn):
        state.$settings.withLock { $0.showsInNotch = isOn }
        return .none

      case let .notificationsSwitched(isOn):
        state.$settings.withLock { $0.notifies = isOn }
        guard isOn, state.permissionStatuses[.notifications]?.isOn != true else { return .none }
        return .run { _ in await permissionPage.open(.notifications) }

      case let .cityNamesSwitched(isOn):
        state.$settings.withLock { $0.showsCityNames = isOn }
        return .none

      case let .tokenSaveTapped(text):
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state.offersFallback, !token.isEmpty else { return .none }
        return .run { send in
          try await keychain.save(Self.tokenService, Self.tokenAccount, token, "Vortex: Air Alerts token")
          await send(.tokenSaved(token))
        } catch: { error, _ in
          logger.error("Saving the alerts.in.ua token failed: \(error, privacy: .public)")
        }

      case let .tokenSaved(token):
        // Checked at once, then every 15 minutes.
        return .merge(use(token: token, &state), .send(.checkToken))

      case .tokenRemoveTapped:
        return .merge(
          .run { _ in await keychain.delete(Self.tokenService, Self.tokenAccount) },
          .cancel(id: CancelID.tokenCheck),
          use(token: nil, &state)
        )

      case .tryTokenAgainTapped:
        return readToken(state)

      case let .forceFallbackSwitched(isOn):
        let before = state.source
        state.forcesFallback = isOn
        return sourceChanged(from: before, at: elapsedTime(), &state)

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
  private func primaryAnswered(_ outcome: Outcome, _ state: inout State) -> Effect<Action> {
    let instant = elapsedTime()
    state.now = now
    let before = state.source
    var age: Duration?
    var regions: Effect<Action> = .none
    switch outcome {
    case let .answer(response) where isOlderThanShown(response, at: instant, state):
      break
    case let .answer(response) where response.status == 200:
      if let snapshot = try? Snapshot(siren: response.body) {
        state.primary = Answer(validator: response.header("ETag"), snapshot: snapshot)
        age = Polling.snapshotAge(response)
        regions = askForRegions(ifUnknownIn: snapshot, at: instant, state)
      }
    case let .answer(response) where response.status == 304 && state.primary != nil:
      age = Polling.snapshotAge(response)
    case .answer, .refused, .offline, .failed:
      break
    }
    state.isOffline = outcome == .offline
    if let age {
      state.primaryFailures = 0
      if age <= Freshness.oldestLiveSnapshot {
        state.sources.primaryAnswered(at: instant)
        state.primaryHeardAt = now
        state.primaryIsSilent = false
      } else {
        state.sources.primaryFailed()
        state.primaryIsSilent = true
      }
    } else {
      state.primaryFailures += 1
      state.sources.primaryFailed()
      state.primaryIsSilent = true
    }
    state.sources.update(at: instant, hasToken: state.hasUsableToken)

    // A failure changes nothing on screen: the data just ages, and the read at its next edge stays.
    var effects = [sourceChanged(from: before, at: instant, &state), regions, noDataNews(&state)]
    if state.source == .primary, let age, let answer = state.primary {
      effects.append(show(answer.snapshot, at: instant, snapshotAge: age, &state))
    }
    if let wait = next(
      after: outcome, every: Polling.primaryEvery, failures: state.primaryFailures, isGood: age != nil, tooMany: Polling.longestWait
    ) {
      // Up to 2 s more after a good answer, so Macs don't ask in step.
      let jitter = age == nil ? .zero : random { Duration.milliseconds(Int.random(in: Polling.jitterMilliseconds, using: &$0)) }
      effects.append(after(wait + jitter, .pollPrimary, id: .primary))
    }
    return .merge(effects)
  }

  /// alerts.in.ua's answer, while it stands in: as siren.pp.ua's, every 20 s, and 10 minutes after a 429 without
  /// Retry-After; a 401 or a 403 refuses the token, and siren.pp.ua is back on its own. A full answer is read against
  /// the tree, without its own cities, which only the tree tells: it counts only once the tree is read.
  private func fallbackAnswered(_ outcome: Outcome, _ state: inout State) -> Effect<Action> {
    let instant = elapsedTime()
    state.now = now
    let before = state.source
    var isGood = false
    switch outcome {
    case let .answer(response) where response.status == 200:
      if let tree = state.regions, let snapshot = try? Snapshot(alertsInUA: response.body) {
        state.fallback = Answer(validator: response.header("Last-Modified"), snapshot: snapshot.known(in: tree))
        isGood = true
      }
    case let .answer(response) where response.status == 304:
      isGood = state.fallback != nil
    case let .answer(response) where [401, 403].contains(response.status):
      state.tokenProblem = .refused
    case .answer, .refused, .offline, .failed:
      break
    }
    state.fallbackFailures = isGood ? 0 : state.fallbackFailures + 1
    state.sources.update(at: instant, hasToken: state.hasUsableToken)

    var effects = [sourceChanged(from: before, at: instant, &state)]
    guard state.source == .fallback else { return .merge(effects) }
    if isGood, let answer = state.fallback {
      effects.append(show(answer.snapshot, at: instant, snapshotAge: .zero, &state))
    }
    if let wait = next(
      after: outcome, every: Polling.fallbackEvery, failures: state.fallbackFailures, isGood: isGood, tooMany: Polling.fallbackTooMany
    ) {
      effects.append(after(wait, .pollFallback, id: .fallback))
    }
    return .merge(effects)
  }

  /// Whether siren.pp.ua's answer, in use, tells a snapshot taken before the one shown: it never replaces it. alerts.in.ua
  /// tells no age, so while it stands in nothing is compared.
  private func isOlderThanShown(_ response: InternetResponse, at instant: Duration, _ state: State) -> Bool {
    guard state.source == .primary, let age = Polling.snapshotAge(response) else { return false }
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

  /// The wait before a source's next request: `every` after a good answer, doubled for each failure in a row up to a
  /// minute; after a 429, its Retry-After or else `tooMany`, never less than that back-off; nil after a refusal, which
  /// stops its loop.
  private func next(after outcome: Outcome, every: Duration, failures: Int, isGood: Bool, tooMany: Duration) -> Duration? {
    let backOff = isGood ? every : Polling.wait(every: every, failures: failures)
    switch outcome {
    case .refused: return nil
    case let .answer(response) where response.status == 429: return max(response.retryAfter(now: now) ?? tooMany, backOff)
    case .answer, .offline, .failed: return backOff
    }
  }

  // MARK: - What shows

  /// A good answer of the source in use goes on screen: its alerts, its freshness, and its news over the hromada.
  private func show(_ snapshot: Snapshot, at instant: Duration, snapshotAge: Duration, _ state: inout State) -> Effect<Action> {
    state.snapshot = snapshot
    state.shownSource = state.source
    state.freshness.answered(at: instant, snapshotAge: snapshotAge)
    state.updatedAt = now.addingTimeInterval(-(snapshotAge / .seconds(1)))
    return .merge(reread(at: instant, &state), news(&state))
  }

  /// The reading as the data's age gives it, read again just past its next edge. Without one, a read already waiting
  /// stays: the start's, which tells when siren.pp.ua that never answered is stale.
  private func reread(at instant: Duration, _ state: inout State) -> Effect<Action> {
    state.reading = state.freshness.reading(at: instant)
    let told = noDataNews(&state)
    guard let wait = state.freshness.untilChange(at: instant) else { return told }
    return .merge(told, after(wait, .reread, id: .reread))
  }

  /// A notification when the data is gone because siren.pp.ua isn't answering, and alerts.in.ua doesn't stand in, with
  /// the hint when a token would let it; or because the Mac is offline, with none: once, not again until live data.
  /// Never when the data is gone only as nothing shows the alerts, so nothing asks for them.
  private func noDataNews(_ state: inout State) -> Effect<Action> {
    if state.reading == .live { state.toldNoData = false }
    guard state.reading == .noData, !state.toldNoData, state.isShown, state.primarySilence(at: now) != nil else { return .none }
    state.toldNoData = true
    var body = state.outage == .offline
      ? String(localized: "No internet", bundle: .module)
      : String(localized: "siren.pp.ua isn't answering", bundle: .module)
    if state.outage == .addToken {
      body += " · " + String(localized: "Add an alerts.in.ua token as a backup source", bundle: .module)
    }
    return post(Self.noDataNotification, String(localized: "No alert data", bundle: .module), body, state)
  }

  /// The place's news, never by duration: an alarm in the notch and a notification, at the level its card shows, when
  /// a region over it newly carries a fresh air alert, or one inside it while no fresh alert covered all of it, as we
  /// don't know which part of an oblast the person is in, or a red one while the card isn't red; a part's notification
  /// names the level that started there, and a part at that level first. One whose end was posted, back with the same
  /// start, is a start again whatever its age, but for one of a day on a part alone, and is notified without the alarm,
  /// which only a fresh alert raises. A green flash and a notification once no fresh alert is left over it or inside
  /// it, and a fresh one has ended, or one of a day that its card showed, leaving it calm; one of a day on a part alone
  /// is background. So a day passing and a source's other start time are no news, though the alarm ends as soon as no
  /// fresh alert is left, whether it ended or turned a day old. A start may come from late data, an end only from live
  /// data.
  /// The first answer only tells what is seen; late data, and the first answer after a switch of source, only add to
  /// it, and that one weighs presence alone: a switch ends nothing. A hromada has nothing inside it.
  private func news(_ state: inout State) -> Effect<Action> {
    guard state.reading != .noData, let hromada = state.hromada, let regions = state.regions, let snapshot = state.snapshot
    else { return .none }
    let current = snapshot.airAlerts(over: hromada.id, in: regions)
    guard let seen = state.seen else {
      state.seen = current
      return .none
    }
    let switched = state.switchedSource
    let left = state.reading == .live && !switched ? current : seen.union(current)
    state.seen = left
    state.switchedSource = false
    let now = state.now
    /// Whether an alert under a day old is among them.
    func hasFresh(_ alerts: Set<Alert>) -> Bool {
      alerts.contains { !$0.isLongRunning(at: now) }
    }
    /// Whether these no longer hold the alert: none on its region at its level or higher, so a red level that drops back
    /// to a yellow ends, and a new start time ends nothing.
    func hasEnded(_ alert: Alert, by alerts: Set<Alert>) -> Bool {
      !alerts.contains { $0.region == alert.region && $0.level >= alert.level }
    }
    /// Whether the card shows the alerts of a day among these: while they cover the place, on it, around it or on all
    /// its parts; one on a part alone is background.
    func showsDaysAlerts(_ alerts: Set<Alert>) -> Bool {
      regions.isCovered(hromada.id, by: Set(alerts.filter { $0.isLongRunning(at: now) }.map(\.region)))
    }
    // Back after its all clear: the same region and start.
    let back = current.filter { alert in state.cleared.contains { $0.region == alert.region && $0.since == alert.since } }
    state.cleared = state.cleared.filter { hasEnded($0, by: current) }
    // What is new: an alert on a region that carried none, over the place, or inside it while no fresh alert covered
    // all of it; or a red one on a region that carried no red while the card wasn't red, except on a switch's first
    // answer.
    let carried = Set(seen.map(\.region))
    let carriedRed = Set(seen.filter { $0.level == .red }.map(\.region))
    let wasRed = seen.contains { $0.airLevel(at: now) == .red }
    let over = Set(regions.lineage(of: hromada.id))
    let wasCovered = regions.isCovered(hromada.id, by: Set(seen.filter { !$0.isLongRunning(at: now) }.map(\.region)))
    let new = current.filter {
      !carried.contains($0.region) && (over.contains($0.region) || !wasCovered)
        || (!wasRed && !switched && $0.level == .red && !carriedRed.contains($0.region))
    }
    // A fresh one starts; one of a day only back after its all clear, while the card shows it.
    let started = new.filter { !$0.isLongRunning(at: now) || back.contains($0) && showsDaysAlerts(current) }
    // No fresh alert is left over the place or inside it: its alarm ends, whether the last one ended or turned a day
    // old, even as one of a day comes back, which raises none.
    if !hasFresh(left) { state.alarmLevel = nil }
    if !started.isEmpty, let air = state.hromadaStatus?.air, let level = air.level {
      if hasFresh(started) {
        state.alarms += 1
        state.alarmLevel = level
      }
      // Over a part: the strongest level that started and where, the first part at that level and how many more.
      if case .partial = air, let parts = regions.alerted(by: started, at: now) {
        let place = parts.places.shownNames ?? hromada.shownName
        return post(Self.startNotification, hromada.kind.partialAlert, "\(parts.level.name) · \(place)", state)
      }
      return post(Self.startNotification, String(localized: "Air alert", bundle: .module), "\(level.name) · \(hromada.shownName)", state)
    }
    // The all clear needs no fresh alert left, and a fresh one to have ended, or one of a day that the card showed,
    // leaving the place calm: a day passing is no news, nor a new start time for an alert that goes on.
    guard !hasFresh(left) else { return .none }
    let ended = seen.filter { hasEnded($0, by: left) }
    let showed = showsDaysAlerts(seen)
    guard hasFresh(ended) || showed && !showsDaysAlerts(left) else { return .none }
    // The ends it posts: the fresh alerts', and those of a day the card showed.
    state.cleared.formUnion(ended.filter { !$0.isLongRunning(at: now) || showed })
    state.endFlashes += 1
    return post(Self.endNotification, String(localized: "All clear", bundle: .module), hromada.shownName, state)
  }

  private func post(_ id: String, _ title: String, _ body: String, _ state: State) -> Effect<Action> {
    guard state.settings.notifies else { return .none }
    return .run { _ in await notifications.post(id, title, body, []) }
  }

  /// The token from now on, read at the start, saved or removed, with no problem known yet: a siren.pp.ua already stale
  /// hands over to alerts.in.ua at once.
  private func use(token: String?, _ state: inout State) -> Effect<Action> {
    let before = state.source
    state.token = token
    state.tokenProblem = nil
    state.sources.update(at: elapsedTime(), hasToken: state.hasUsableToken)
    return sourceChanged(from: before, at: elapsedTime(), &state)
  }

  /// siren.pp.ua is asked from now on, at the start or after a pause, a sleep or nothing showing the alerts: how long it
  /// isn't answering counts from now, not from before the pause.
  private func askedAgain(_ state: inout State) {
    state.primaryHeardAt = now
    state.primaryIsSilent = false
    state.isOffline = false
  }

  /// Nothing shows the alerts: the request waits until something does, and no other moves meanwhile.
  private func whenShown(_ action: Action, _ state: inout State) -> Effect<Action> {
    if !state.waiting.contains(action) { state.waiting.append(action) }
    return .none
  }

  /// Asks again after a wake, as the sleep stopped the sources' loops: siren.pp.ua after `wait`, and alerts.in.ua too
  /// while it stands in.
  private func resume(after wait: Duration, _ state: State) -> Effect<Action> {
    let fallback = state.source == .fallback ? after(wait, .pollFallback, id: .fallback) : .none
    return .merge(after(wait, .pollPrimary, id: .primary), fallback)
  }

  /// When the source changes: alerts.in.ua is asked at once, siren.pp.ua's token check waits; back on siren.pp.ua,
  /// alerts.in.ua is no longer asked, and a token it didn't refuse is checked in 15 minutes.
  private func sourceChanged(from before: SourceSwitch.Source, at instant: Duration, _ state: inout State) -> Effect<Action> {
    guard state.source != before else { return .none }
    state.switchedSource = true
    switch state.source {
    case .fallback:
      state.fallbackFailures = 0
      return .merge(.send(.pollFallback), .cancel(id: CancelID.tokenCheck))
    case .primary:
      let check: Effect<Action> = state.hasUsableToken ? after(SourceSwitch.standbyCheck, .checkToken, id: .tokenCheck) : .none
      return .merge(.cancel(id: CancelID.fallback), check)
    }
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

  /// The token, once per start: a refused read shows "Try again", and siren.pp.ua serves alone.
  private func readToken(_ state: State) -> Effect<Action> {
    guard state.offersFallback else { return .none }
    return .run { send in
      do {
        await send(.tokenRead(try await keychain.read(Self.tokenService, Self.tokenAccount)))
      } catch {
        await send(.tokenUnreadable)
      }
    }
    .cancellable(id: CancelID.token, cancelInFlight: true)
  }

  /// How long until the region list is a week old; at once when it was never checked.
  private func regionsDue(_ state: State) -> Duration {
    guard let checked = state.regionsCheck?.checkedAt else { return .zero }
    let left = checked.addingTimeInterval(Double(Polling.regionsEvery.components.seconds)).timeIntervalSince(now)
    return .seconds(max(left, 0))
  }

  private func listenToPower() -> Effect<Action> {
    .run { send in
      for await event in system.powerEvents() {
        await send(.power(event))
      }
    }
    .cancellable(id: CancelID.power, cancelInFlight: true)
  }

  /// Durations and the notch's elapsed time move on every minute.
  private func minuteTicks() -> Effect<Action> {
    .run { send in
      for await _ in clock.timer(interval: .seconds(60)) {
        await send(.minute)
      }
    }
    .cancellable(id: CancelID.minute, cancelInFlight: true)
  }
}

extension DependencyValues {
  /// Time on a clock that keeps counting while the Mac sleeps, from a start of its own: what `Freshness` and
  /// `SourceSwitch` measure. Live, the continuous clock; a test gives its test clock's.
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
