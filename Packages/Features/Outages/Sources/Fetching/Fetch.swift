import Foundation
import VortexPlatform

/// How a round of fetching ended.
enum RoundResult: Equatable, Sendable {
  /// A source gave the queue's schedule.
  case updated(OutageSchedule)
  /// Every source that answered lacks the queue, and none failed: the operator has renumbered its queues.
  case queueGone
  /// No source gave the schedule, and one failed at least; how long a server asked to be left alone, if one did.
  case failed(retryAfter: TimeInterval?)
}

/// Why a source's answer couldn't be had over HTTP.
enum FetchError: Error, Equatable {
  case status(Int)
  /// 429, with the seconds its Retry-After asks for.
  case tooManyRequests(retryAfter: TimeInterval?)
}

/// Fetching a queue's schedule: a round over the operator's sources, and the last good one saved.
enum Fetch {
  /// The sources in order, until one gives the queue's schedule. `previous` is the schedule shown now: when a source's
  /// answers haven't changed since it gave that one, it is checked again for `now` instead of read again.
  static func round(
    _ sources: [Source],
    queue: String,
    previous: OutageSchedule?,
    now: Date,
    internet: InternetClient,
    files: FileClient
  ) async -> RoundResult {
    var failed = false
    var retryAfter: TimeInterval?
    for source in sources {
      do {
        return .updated(
          try await fetch(source, queue: queue, previous: previous, now: now, internet: internet, files: files)
        )
      } catch ScheduleError.unknownQueue {
        continue
      } catch {
        logger.notice("\(source.savedFile.lastPathComponent, privacy: .public) failed: \(error, privacy: .public)")
        failed = true
        if case let FetchError.tooManyRequests(seconds?) = error { retryAfter = max(retryAfter ?? 0, seconds) }
      }
    }
    return failed ? .failed(retryAfter: retryAfter) : .queueGone
  }

  /// The newest schedule the sources' saved answers give for the queue, each read as of when it came: shown with its
  /// age until a round gives a new one.
  static func lastGood(_ sources: [Source], queue: String, files: FileClient) async -> OutageSchedule? {
    var newest: OutageSchedule?
    for source in sources {
      guard let saved = await SavedAnswers.load(source, files: files) else { continue }
      let bodies = source.requests(queue: queue).compactMap { saved.answer($0)?.body }
      guard let schedule = try? source.read(bodies, queue: queue, now: saved.fetched) else { continue }
      if schedule.fetched > newest?.fetched ?? .distantPast { newest = schedule }
    }
    return newest
  }

  /// One source's schedule: each of its requests, conditional on the answer saved; a 304, or outage-data-ua's same
  /// version, keeps the saved answer. The answers are saved once they give a schedule.
  private static func fetch(
    _ source: Source,
    queue: String,
    previous: OutageSchedule?,
    now: Date,
    internet: InternetClient,
    files: FileClient
  ) async throws -> OutageSchedule {
    let saved = await SavedAnswers.load(source, files: files)
    var answers: [SavedAnswers.Answer] = []
    var isUnchanged = true
    for url in source.requests(queue: queue) {
      let old = saved?.answer(url)
      var headers: [String: String] = [:]
      headers["If-None-Match"] = old?.etag
      headers["If-Modified-Since"] = old?.lastModified
      let response = try await internet.get(OutagesFeature.id, InternetRequest(url: url, headers: headers))
      switch response.status {
      case 304:
        guard let old else { throw FetchError.status(304) }
        answers.append(old)
      case 200:
        let version = source.version(of: response.body)
        if let old, version != nil, version == old.version {
          answers.append(old)
        } else {
          isUnchanged = false
          answers.append(
            SavedAnswers.Answer(
              url: url, body: response.body, etag: response.header("ETag"),
              lastModified: response.header("Last-Modified"), version: version
            )
          )
        }
      case 429:
        throw FetchError.tooManyRequests(retryAfter: response.header("Retry-After").flatMap(TimeInterval.init))
      default:
        throw FetchError.status(response.status)
      }
    }
    let schedule = if isUnchanged, let previous, previous.source == source, previous.queue == queue {
      try previous.fetchedAgain(at: now)
    } else {
      try source.read(answers.map(\.body), queue: queue, now: now)
    }
    await SavedAnswers(fetched: now, answers: answers).save(source, files: files)
    return schedule
  }
}
