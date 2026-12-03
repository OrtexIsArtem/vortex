import Foundation

/// How fresh the alerts on screen are, measured on the Mac from the last good answer, never from the source's clock: by
/// age only, so a failure never ends Live by itself, it just doesn't refresh the age. Times are on a monotonic timeline
/// that keeps counting while the Mac sleeps (`elapsedTime`).
struct Freshness: Equatable, Sendable {
  enum Reading: Equatable, Sendable {
    /// At most 30 s old, from a snapshot at most 60 s old: the only data that may say there is no alert.
    case live
    /// Up to 3 min old: areas last seen under alert keep it, as last known; the others are unknown.
    case delayed
    /// Older, or never loaded: nothing is known.
    case noData
  }

  static let liveFor = Duration.seconds(30)
  static let delayedFor = Duration.seconds(180)
  /// The oldest snapshot a source may answer with for live data: siren.pp.ua tells its age in `X-Snapshot-Age`.
  static let oldestLiveSnapshot = Duration.seconds(60)
  /// How far two answers about one snapshot may disagree on when it was taken: siren.pp.ua's nginx caches its age, which
  /// can read a few seconds low (Fixtures/README.md).
  static let sameSnapshotSlack = Duration.seconds(5)

  /// When the last good answer came.
  private var answeredAt: Duration?
  /// How old the source said its data was then: the data ages from there.
  private var snapshotAge = Duration.zero
  /// No wake since that answer, and its snapshot young enough.
  private var mayBeLive = false

  /// A good answer: parsed in full, or a 304 saying the last one still holds.
  mutating func answered(at instant: Duration, snapshotAge: Duration = .zero) {
    answeredAt = instant
    self.snapshotAge = snapshotAge
    mayBeLive = snapshotAge <= Self.oldestLiveSnapshot
  }

  /// The Mac woke from sleep: never live until the next good answer.
  mutating func woke() {
    mayBeLive = false
  }

  /// Whether an answer at `instant`, from a snapshot `snapshotAge` old, was taken before the data shown, by more than
  /// the slack: it never replaces it.
  func isOlder(at instant: Duration, snapshotAge: Duration) -> Bool {
    guard let answeredAt else { return false }
    return (answeredAt - self.snapshotAge) - (instant - snapshotAge) > Self.sameSnapshotSlack
  }

  func reading(at now: Duration) -> Reading {
    guard let answeredAt, now - answeredAt + snapshotAge <= Self.delayedFor else { return .noData }
    return mayBeLive && now - answeredAt <= Self.liveFor ? .live : .delayed
  }

  /// How long until the reading changes as the data ages, just past the edge; nil once there is no data.
  func untilChange(at now: Duration) -> Duration? {
    guard let answeredAt else { return nil }
    let past = Duration.milliseconds(1)
    switch reading(at: now) {
    case .live: return Self.liveFor - (now - answeredAt) + past
    case .delayed: return Self.delayedFor - (now - answeredAt + snapshotAge) + past
    case .noData: return nil
    }
  }
}

extension Freshness {
  /// What a Home widget says beside its title while the data isn't live.
  enum Label: Equatable, Sendable {
    /// Late, and under 2 min old.
    case delayed
    /// Never loaded.
    case noData
    /// 2 min old or older, whether Delayed or No data: "Updated 2 min ago".
    case updated(ago: Duration)
  }

  /// From this age on, a widget says how old the data is rather than "Delayed" or "No data".
  static let agedAfter = Duration.seconds(120)

  /// The label at `now` for data taken at `updatedAt` (nil before any data): none while the data is live.
  static func label(_ reading: Reading, updatedAt: Date?, now: Date) -> Label? {
    guard let updatedAt else { return .noData }
    if reading == .live { return nil }
    let age = Duration.since(updatedAt, now: now)
    if age >= agedAfter { return .updated(ago: age) }
    return reading == .delayed ? .delayed : .noData
  }
}
