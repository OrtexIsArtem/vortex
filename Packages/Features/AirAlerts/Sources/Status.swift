import Foundation

/// The air alert over an area: the strongest of the alerts covering it, red first, then yellow, then a long-running one.
enum AirLevel: Hashable, Comparable, Sendable {
  /// An air alert of a day or more, as over occupied Luhansk oblast and Crimea: darker red and never counted.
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

/// What an area of the map, or a person's place, shows.
enum AreaState: Hashable, Sendable {
  /// No alert. Only live data says so.
  case calm
  /// An air alert over all of it.
  case alert(AirLevel)
  /// An air alert over a part of it, a hromada or a city in the raion, a raion in the oblast: hatched on the map.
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

/// What the person's place is under, a hromada, a raion or an oblast: the alerts on it and the regions above it, which
/// cover all of it, and those on the places inside it, which cover a part.
struct PlaceStatus: Equatable, Sendable {
  /// Calm, an alert over all of it or over a part, or unknown. A hromada is never partly under one.
  var air: AreaState
  /// When the air alerts at its level began: the earliest of them.
  var since: Date?
  /// The other kinds of alert over all of it, its badges.
  var others: [Alert.Kind]

  static let unknown = PlaceStatus(air: .unknown, since: nil, others: [])
}

extension Snapshot {
  /// Whether an air alert is on a region the tree lacks, as after siren.pp.ua renumbered or added one: it may be over any
  /// place. The source's test region is none.
  func hasUnknownRegion(in tree: RegionTree) -> Bool {
    alerts.contains { $0.kind == .air && tree.regions[$0.region] == nil && $0.region != RegionTree.testRegion }
  }

  /// The air alerts over the place and inside it, at the strongest level among them, so a fresh one outranks one of a
  /// day, since the earliest at that level: over all of it while they cover it, by its own, an enclosing region's or
  /// one on each of its raions, else over a part. While any are fresh, the fresh ones alone tell which. Those of a day
  /// count only while they cover it: one on a part is background, shown on the map and in the list alone.
  func status(of place: RegionID, in tree: RegionTree, reading: Freshness.Reading, at now: Date) -> PlaceStatus {
    guard reading != .noData else { return .unknown }
    let all = airAlerts(over: place, in: tree)
    let fresh = all.filter { !$0.isLongRunning(at: now) }
    let air = tree.isCovered(place, by: Set(all.subtracting(fresh).map(\.region))) ? all : fresh
    let level = air.compactMap { $0.airLevel(at: now) }.max()
    let coversAll = tree.isCovered(place, by: Set((fresh.isEmpty ? air : fresh).map(\.region)))
    let lineage = Set(tree.lineage(of: place))
    return PlaceStatus(
      air: (level.map { coversAll ? AreaState.alert($0) : .partial($0) } ?? .calm).read(reading),
      since: air.filter { level != nil && $0.airLevel(at: now) == level }.map(\.since).min(),
      others: Alert.Kind.allCases.filter { kind in
        kind != .air && alerts.contains { $0.kind == kind && lineage.contains($0.region) }
      }
    )
  }

  /// The air alerts over a place or a part of it, of any age: what its status reads, and what its news weighs.
  func airAlerts(over place: RegionID, in tree: RegionTree) -> Set<Alert> {
    let regions = Set(tree.lineage(of: place)).union(tree.parts(of: place))
    return alerts.filter { $0.kind == .air && regions.contains($0.region) }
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

extension RegionTree {
  /// The places these air alerts are on, as a start notification names where they started: at their strongest level,
  /// the places at that level first, then the rest, each in the picker's order, so the place named after the level is
  /// one at that level. Nil without an air alert.
  func alerted(by alerts: Set<Alert>, at now: Date) -> (level: AirLevel, places: [Region])? {
    guard let level = alerts.compactMap({ $0.airLevel(at: now) }).max() else { return nil }
    let atLevel = Set(alerts.filter { $0.airLevel(at: now) == level }.map(\.region))
    let regions = Set(alerts.filter { $0.kind == .air }.map(\.region))
    let alerted = places.filter { regions.contains($0.id) }
    return (level, alerted.filter { atLevel.contains($0.id) } + alerted.filter { !atLevel.contains($0.id) })
  }
}
