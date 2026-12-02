/// Where alerts come from: siren.pp.ua, or, while it is stale and only with the person's token, alerts.in.ua. Times are
/// on the poller's monotonic timeline, as `Freshness`'s.
struct SourceSwitch: Equatable, Sendable {
  enum Source: Equatable, Sendable {
    /// siren.pp.ua, which needs no token.
    case primary
    /// alerts.in.ua with the person's token.
    case fallback
  }

  /// How long the primary may go without a good answer before the fallback takes over.
  static let staleAfter = Duration.seconds(30)
  /// Good answers in a row from the primary that bring it back.
  static let answersToReturn = 3
  /// While the primary serves, how often a token is checked, so the fallback is known to work when it's needed.
  static let standbyCheck = Duration.seconds(15 * 60)

  private(set) var source = Source.primary
  /// The primary's last good answer, or the start, before its first.
  private var primaryAnsweredAt: Duration
  private var answersInARow = 0

  init(startedAt start: Duration) {
    primaryAnsweredAt = start
  }

  /// A good answer from the primary: parsed in full, or a 304, from a snapshot fresh enough to be live.
  mutating func primaryAnswered(at instant: Duration) {
    primaryAnsweredAt = instant
    answersInARow += 1
    if source == .fallback, answersInARow >= Self.answersToReturn {
      source = .primary
    }
  }

  /// Anything else from the primary: an error, or an answer too old to be live.
  mutating func primaryFailed() {
    answersInARow = 0
  }

  /// Takes the fallback once the primary has had no good answer for 30 s, and only with a token; without one, the
  /// primary.
  mutating func update(at now: Duration, hasToken: Bool) {
    if !hasToken {
      source = .primary
    } else if source == .primary, now - primaryAnsweredAt > Self.staleAfter {
      source = .fallback
      answersInARow = 0
    }
  }
}
