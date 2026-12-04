import Foundation

/// The person's place's news, never by duration: when its alerts start, when the all clear comes, and while the notch's
/// alarm is on. The feature posts the news and counts the alarms and flashes; this value only weighs the alerts.
///
/// - The first answer only tells what is seen: the air alerts over the place or a part of it, of any age.
/// - A start: a region over the place newly carries an alert under a day old; or one inside it does while no such alert
///   covered all of it, as which part of an oblast the person is in is unknown; or a red one comes on a region that
///   carried no red while the place's level wasn't red.
/// - An alert whose end the all clear posted, back with the same region and start, as after a gap in the data, is a
///   start again, whatever its age, while the place's status shows it: never one of a day on a part alone.
/// - A start alarms the notch at the place's level, as its status reads it, only while an alert under a day old is
///   among what started. The alarm ends as soon as none is left over the place or inside it, whether one ended or
///   turned a day old.
/// - An alert has ended once its region carries none at its level or higher: a red one when its region is back to
///   yellow; never as its start moves, or as siren.pp.ua writes its two levels as two alerts or as one.
/// - The all clear: no alert under a day old is left over the place or inside it, and one has ended, or those of a day
///   that the place's status showed have, leaving it calm. One of a day on a part alone is background.
/// - Live data tells every alert; late data only adds to what is seen, so it may start an alert but never ends one.
///
/// A hromada has nothing inside it.
struct News: Equatable, Sendable {
  /// What an answer brings.
  enum Change: Equatable, Sendable {
    /// These alerts started over the place or a part of it; `alarms` while one under a day old is among them.
    case start(Set<Alert>, alarms: Bool)
    /// The all clear.
    case end
  }

  /// The air alerts over the place or a part of it, of any age, as the data last saw them: what the news weighs and the
  /// notch shows. Nil before the first answer.
  private(set) var seen: Set<Alert>?
  /// The alerts whose end the all clear posted, until their region carries one at their level or higher again.
  private(set) var cleared: Set<Alert> = []
  /// The level the notch's alarm is at; nil while none is on.
  private(set) var alarmLevel: AirLevel?

  /// Weighs the alerts of an answer of that freshness over the place: the start or the all clear they bring, or nil.
  /// No data tells nothing.
  mutating func read(_ snapshot: Snapshot, reading: Freshness.Reading, place: RegionID, in tree: RegionTree, at now: Date) -> Change? {
    guard reading != .noData else { return nil }
    let current = snapshot.airAlerts(over: place, in: tree)
    guard let seen else {
      self.seen = current
      return nil
    }
    let left = reading == .live ? current : seen.union(current)
    self.seen = left
    /// Whether an alert under a day old is among them.
    func hasFresh(_ alerts: Set<Alert>) -> Bool {
      alerts.contains { !$0.isLongRunning(at: now) }
    }
    /// Whether these no longer hold the alert: none on its region at its level or higher.
    func hasEnded(_ alert: Alert, by alerts: Set<Alert>) -> Bool {
      !alerts.contains { $0.region == alert.region && $0.level >= alert.level }
    }
    /// Whether the place's status shows the alerts of a day among these: while they cover it, on it, around it or on
    /// all its parts.
    func showsDaysAlerts(_ alerts: Set<Alert>) -> Bool {
      tree.isCovered(place, by: Set(alerts.filter { $0.isLongRunning(at: now) }.map(\.region)))
    }
    // Back after its all clear: the same region and start.
    let back = current.filter { alert in cleared.contains { $0.region == alert.region && $0.since == alert.since } }
    cleared = cleared.filter { hasEnded($0, by: current) }
    // What is new: an alert on a region that carried none, over the place, or inside it while no fresh alert covered
    // all of it; or a red one on a region that carried no red while the place wasn't red.
    let carried = Set(seen.map(\.region))
    let carriedRed = Set(seen.filter { $0.level == .red }.map(\.region))
    let wasRed = seen.contains { $0.airLevel(at: now) == .red }
    let over = Set(tree.lineage(of: place))
    let wasCovered = tree.isCovered(place, by: Set(seen.filter { !$0.isLongRunning(at: now) }.map(\.region)))
    let new = current.filter {
      !carried.contains($0.region) && (over.contains($0.region) || !wasCovered)
        || (!wasRed && $0.level == .red && !carriedRed.contains($0.region))
    }
    // A fresh one starts; one of a day only back after its all clear, while the status shows it.
    let started = new.filter { !$0.isLongRunning(at: now) || back.contains($0) && showsDaysAlerts(current) }
    // No fresh alert is left: the alarm ends, even as one of a day comes back, which raises none.
    if !hasFresh(left) { alarmLevel = nil }
    if !started.isEmpty, let level = snapshot.status(of: place, in: tree, reading: reading, at: now).air.level {
      if hasFresh(started) { alarmLevel = level }
      return .start(started, alarms: hasFresh(started))
    }
    guard !hasFresh(left) else { return nil }
    let ended = seen.filter { hasEnded($0, by: left) }
    let showed = showsDaysAlerts(seen)
    guard hasFresh(ended) || showed && !showsDaysAlerts(left) else { return nil }
    // The ends it posts: the fresh alerts', and those of a day the status showed.
    cleared.formUnion(ended.filter { !$0.isLongRunning(at: now) || showed })
    return .end
  }
}
