import Foundation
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
/// answer at all, as the Mac has no connection, or for another reason.
enum Outcome: Equatable, Sendable {
  case answer(InternetResponse)
  case refused(InternetRefusal)
  /// macOS says the Mac isn't connected, or the connection dropped during the request: no source is to blame.
  case offline
  /// A timeout, a host that can't be reached, an answer cut short.
  case failed

  /// How a request that threw ended.
  init(_ error: any Error) {
    switch error {
    case let refusal as InternetRefusal: self = .refused(refusal)
    case let error as URLError where error.code == .notConnectedToInternet || error.code == .networkConnectionLost:
      self = .offline
    default: self = .failed
    }
  }
}

/// A source's last full answer, and what makes the source answer 304 while it still holds: its ETag or Last-Modified.
struct Answer: Equatable, Sendable {
  var validator: String?
  var snapshot: Snapshot
}
