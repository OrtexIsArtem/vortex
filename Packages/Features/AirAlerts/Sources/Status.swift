import Foundation

/// The air alert over an area: the strongest of the alerts covering it, red first, then yellow, then a long-running one.
enum AirLevel: Hashable, Comparable, Sendable {
  /// An air alert of a day or more, as over occupied Luhansk oblast and Crimea: darker red, never notified, never
  /// counted.
  case longRunning
  case yellow
  case red
}

extension Alert {
  /// An alert running this long is long running.
  static let longRunningAfter: TimeInterval = 24 * 60 * 60

  func isLongRunning(at now: Date) -> Bool {
    now.timeIntervalSince(since) >= Self.longRunningAfter
  }

  /// What the alert fills the map with; nil for the other kinds, which are badges only.
  func airLevel(at now: Date) -> AirLevel? {
    guard kind == .air else { return nil }
    if isLongRunning(at: now) { return .longRunning }
    return level == .yellow ? .yellow : .red
  }
}

/// What an area of the map, or a person's hromada, shows.
enum AreaState: Hashable, Sendable {
  /// No alert. Only live data says so.
  case calm
  /// An air alert over all of it.
  case alert(AirLevel)
  /// An air alert over a part of it, a hromada or a city in the raion: hatched.
  case partial(AirLevel)
  /// Not known: neutral and hatched.
  case unknown

  /// As data of that freshness may show it: live shows everything; delayed keeps alerts, as last known, and knows nothing
  /// of calm areas; no data knows nothing.
  func read(_ reading: Freshness.Reading) -> AreaState {
    switch (reading, self) {
    case (.live, _), (.delayed, .alert), (.delayed, .partial): self
    case (.delayed, _), (.noData, _): .unknown
    }
  }

  /// The level of its alert, over all of it or a part; nil without one.
  var level: AirLevel? {
    switch self {
    case let .alert(level), let .partial(level): level
    case .calm, .unknown: nil
    }
  }
}

/// An air alert over the person's hromada as its news knows it: where and how strong, not since when, so the same alert
/// from the other source is no news.
struct AlertNews: Hashable, Sendable {
  let region: RegionID
  let level: AirLevel
}

/// What a person's hromada is under: the alerts on it, on its raion and on its oblast.
struct PlaceStatus: Equatable, Sendable {
  /// Calm, an alert or unknown: a hromada is never partly under one.
  var air: AreaState
  /// When the air alerts at its level began: the earliest of them.
  var since: Date?
  /// The other kinds of alert over it, its badges.
  var others: [Alert.Kind]

  static let unknown = PlaceStatus(air: .unknown, since: nil, others: [])
}

extension Snapshot {
  func status(of place: RegionID, in tree: RegionTree, reading: Freshness.Reading, at now: Date) -> PlaceStatus {
    guard reading != .noData else { return .unknown }
    let lineage = Set(tree.lineage(of: place))
    let covering = alerts.filter { lineage.contains($0.region) }
    let level = covering.compactMap { $0.airLevel(at: now) }.max()
    return PlaceStatus(
      air: (level.map(AreaState.alert) ?? .calm).read(reading),
      since: covering.filter { level != nil && $0.airLevel(at: now) == level }.map(\.since).min(),
      others: Alert.Kind.allCases.filter { kind in kind != .air && covering.contains { $0.kind == kind } }
    )
  }

  /// The air alerts over a place whose start and end are news, each with when it began; a long-running one never is.
  func news(over place: RegionID, in tree: RegionTree, at now: Date) -> [AlertNews: Date] {
    let lineage = Set(tree.lineage(of: place))
    var news: [AlertNews: Date] = [:]
    for alert in alerts where lineage.contains(alert.region) {
      guard let level = alert.airLevel(at: now), level != .longRunning else { continue }
      let key = AlertNews(region: alert.region, level: level)
      news[key] = min(news[key] ?? alert.since, alert.since)
    }
    return news
  }

  /// The tab's list: the newest alerts first, long-running ones last.
  func list(at now: Date) -> [Alert] {
    alerts.sorted { a, b in
      let longRunning = (a.isLongRunning(at: now), b.isLongRunning(at: now))
      if longRunning.0 != longRunning.1 { return longRunning.1 }
      if a.since != b.since { return a.since > b.since }
      return (a.region, "\(a.kind)") < (b.region, "\(b.kind)")
    }
  }

  /// The alerts in force, long-running ones not counted.
  func count(at now: Date) -> Int {
    alerts.count(where: { !$0.isLongRunning(at: now) })
  }
}
