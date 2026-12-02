import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// When the sources are asked, as the letters to their authors promised, and what their answers say about time.
enum Polling {
  /// siren.pp.ua: every 10 s, and up to 2 s more, so Macs don't ask in step.
  static let primaryEvery = Duration.seconds(10)
  static let jitterMilliseconds = 0...2000
  /// alerts.in.ua, only while it stands in: every 20 s, and 10 minutes after a 429 without Retry-After.
  static let fallbackEvery = Duration.seconds(20)
  static let fallbackTooMany = Duration.seconds(10 * 60)
  /// Errors double the wait, up to a minute; siren.pp.ua's 429 without Retry-After waits that minute.
  static let longestWait = Duration.seconds(60)
  /// After a wake, the first request.
  static let afterWake = Duration.seconds(3)
  /// The region list: once a week, and an hour after a try that failed.
  static let regionsEvery = Duration.seconds(7 * 24 * 60 * 60)
  static let regionsRetry = Duration.seconds(60 * 60)

  /// The wait after `failures` failed requests in a row: `every`, doubled for each, at most a minute.
  static func wait(every: Duration, failures: Int) -> Duration {
    min(every * (1 << min(failures, 6)), longestWait)
  }

  /// What a 429 asks: its Retry-After in seconds; nil when it gives none.
  static func retryAfter(_ response: InternetResponse) -> Duration? {
    response.header("Retry-After").flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.map { .seconds(max($0, 0)) }
  }

  /// How old siren.pp.ua says its snapshot was when it answered (`X-Snapshot-Age`, in seconds), as it does in every
  /// answer, 304s included; nil when it doesn't say, or when its cache served the answer stale, with the age it had
  /// then (`X-Cache-Status: STALE`). Such an answer is never good.
  static func snapshotAge(_ response: InternetResponse) -> Duration? {
    guard response.header("X-Cache-Status") != "STALE",
          let seconds = response.header("X-Snapshot-Age").flatMap(Double.init), seconds.isFinite, seconds >= 0
    else { return nil }
    return .seconds(seconds)
  }
}

/// How a request ended: the server's answer, whatever its status; the client's refusal, which stops that loop; or no
/// answer at all.
enum Outcome: Equatable, Sendable {
  case answer(InternetResponse)
  case refused(InternetRefusal)
  case failed
}

/// A source's last full answer, and what makes the source answer 304 while it still holds: its ETag or Last-Modified.
struct Answer: Equatable, Sendable {
  var validator: String?
  var snapshot: Snapshot
}

/// When the region list was last checked, and its ETag, so the source can say a week later that it still holds.
struct RegionsCheck: Codable, Equatable, Sendable {
  var etag: String?
  var checkedAt: Date
}

extension SharedKey where Self == FileStorageKey<RegionsCheck?>.Default {
  /// DataFolder/AirAlerts/regions-check.json, next to the region list it speaks for.
  static var airAlertsRegionsCheck: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "AirAlerts/regions-check.json")), default: nil]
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
