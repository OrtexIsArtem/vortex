/// How fresh the alerts on screen are, measured on the Mac from the last good answer, never from the source's clock.
/// Times are on a monotonic timeline that keeps counting while the Mac sleeps: the poller's continuous clock, from its
/// start.
struct Freshness: Equatable, Sendable {
  enum Reading: Equatable, Sendable {
    /// At most 30 s old, from a snapshot at most 60 s old: the only data that may say there is no alert.
    case live
    /// Up to 3 min old: areas last seen under alert keep it, as last known; the others are unknown.
    case delayed
    /// Older, never loaded, or the source failing for longer: nothing is known.
    case noData
  }

  static let liveFor = Duration.seconds(30)
  static let delayedFor = Duration.seconds(180)
  /// The oldest snapshot a source may answer with for live data: siren.pp.ua tells its age in `X-Snapshot-Age`.
  static let oldestLiveSnapshot = Duration.seconds(60)

  /// When the last good answer came.
  private var answeredAt: Duration?
  /// No failure, wake or old snapshot since that answer.
  private var mayBeLive = false

  /// A good answer: parsed in full, or a 304 saying the last one still holds.
  mutating func answered(at instant: Duration, snapshotAge: Duration = .zero) {
    answeredAt = instant
    mayBeLive = snapshotAge <= Self.oldestLiveSnapshot
  }

  /// A request that failed, or an answer that wasn't good: never live until the next good one.
  mutating func failed() {
    mayBeLive = false
  }

  /// The Mac woke from sleep: never live until the next good answer.
  mutating func woke() {
    mayBeLive = false
  }

  func reading(at now: Duration) -> Reading {
    guard let answeredAt, now - answeredAt <= Self.delayedFor else { return .noData }
    return mayBeLive && now - answeredAt <= Self.liveFor ? .live : .delayed
  }
}
