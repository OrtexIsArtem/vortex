/// How fresh the alerts on screen are, measured on the Mac from the last good answer, never from the source's clock.
/// Times are on a monotonic timeline that keeps counting while the Mac sleeps (`elapsedTime`).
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

  /// When the last good answer came.
  private var answeredAt: Duration?
  /// How old the source said its data was then: the data ages from there.
  private var snapshotAge = Duration.zero
  /// No failure, wake or old snapshot since that answer.
  private var mayBeLive = false

  /// A good answer: parsed in full, or a 304 saying the last one still holds.
  mutating func answered(at instant: Duration, snapshotAge: Duration = .zero) {
    answeredAt = instant
    self.snapshotAge = snapshotAge
    mayBeLive = snapshotAge <= Self.oldestLiveSnapshot
  }

  /// A request that failed, or an answer that wasn't good: never live until the next good one. The data keeps aging.
  mutating func failed() {
    mayBeLive = false
  }

  /// The Mac woke from sleep: never live until the next good answer.
  mutating func woke() {
    mayBeLive = false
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
