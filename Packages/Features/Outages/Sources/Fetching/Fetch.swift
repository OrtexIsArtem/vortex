import Foundation
import VortexPlatform

/// How a round of fetching ended.
enum RoundResult: Equatable, Sendable {
  /// A source gave the queue's schedule.
  case updated(OutageSchedule)
  /// Every source that answered lacks the queue, and none failed: the operator has renumbered its queues.
  case queueGone
  /// No source gave the schedule, and one failed at least, or waited out its Retry-After. `lacksQueue`: another answered
  /// without the queue, so the schedule shown till now may be of a queue that's gone.
  case failed(lacksQueue: Bool)
}

/// Why a source gave no answers.
enum FetchError: Error, Equatable {
  /// An answer of this status, and when its Retry-After lets the source be asked again, if it has one.
  case status(Int, retryAfter: Date?)
  /// The source asked by a Retry-After not to be asked till then: it isn't.
  case waiting(until: Date)
}

/// Fetching a queue's schedule: a round over the operator's sources, and the last good one saved.
enum Fetch {
  /// The sources in order, until one gives the queue's schedule.
  static func round(
    _ sources: [Source],
    queue: String,
    now: Date,
    internet: InternetClient,
    files: FileClient
  ) async -> RoundResult {
    var failed = false
    var lacksQueue = false
    for source in sources {
      do {
        return .updated(try await fetch(source, queue: queue, now: now, internet: internet, files: files))
      } catch ScheduleError.unknownQueue {
        lacksQueue = true
      } catch {
        logger.notice("\(source.savedFile.lastPathComponent, privacy: .public) failed: \(error, privacy: .public)")
        failed = true
      }
    }
    return failed ? .failed(lacksQueue: lacksQueue) : .queueGone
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

  /// One source's schedule: each of its requests, conditional on the answer saved, which a 304 gives back to be read
  /// again; one the schedule can do without is read as empty when it fails. The answers are saved once they give a
  /// schedule, or show the queue gone. A source that asked by a Retry-After to wait, on a page it can't do without, is
  /// skipped till then.
  private static func fetch(
    _ source: Source,
    queue: String,
    now: Date,
    internet: InternetClient,
    files: FileClient
  ) async throws -> OutageSchedule {
    var saved = await SavedAnswers.load(source, files: files) ?? SavedAnswers(fetched: .distantPast, answers: [])
    if let notBefore = saved.notBefore, now < notBefore { throw FetchError.waiting(until: notBefore) }
    var answers: [SavedAnswers.Answer] = []
    for url in source.requests(queue: queue) {
      do {
        answers.append(try await answer(url, old: saved.answer(url), now: now, internet: internet))
      } catch {
        guard source.canDoWithout(url) else {
          if case let FetchError.status(_, retryAfter?) = error {
            // Skipped till then, its saved answers kept.
            saved.notBefore = retryAfter
            await saved.save(source, files: files)
          }
          throw error
        }
        answers.append(SavedAnswers.Answer(url: url, body: Data()))
      }
    }
    let fresh = SavedAnswers(fetched: now, answers: answers, notBefore: saved.notBefore)
    do {
      let schedule = try source.read(answers.map(\.body), queue: queue, now: now)
      await fresh.save(source, files: files)
      return schedule
    } catch ScheduleError.unknownQueue(let missing) {
      // Answers without the queue replace the older ones too, so that no relaunch brings its schedule back from those.
      await fresh.save(source, files: files)
      throw ScheduleError.unknownQueue(missing)
    }
  }

  /// One request's answer, asked whether it changed since `old`: a 304 gives `old` back.
  private static func answer(
    _ url: URL,
    old: SavedAnswers.Answer?,
    now: Date,
    internet: InternetClient
  ) async throws -> SavedAnswers.Answer {
    var headers: [String: String] = [:]
    headers["If-None-Match"] = old?.etag
    headers["If-Modified-Since"] = old?.lastModified
    let response = try await internet.get(OutagesFeature.id, InternetRequest(url: url, headers: headers))
    if response.status == 304, let old { return old }
    guard response.status == 200 else {
      throw FetchError.status(response.status, retryAfter: response.retryAfter(now: now))
    }
    return SavedAnswers.Answer(
      url: url, body: response.body, etag: response.header("ETag"), lastModified: response.header("Last-Modified")
    )
  }
}

extension InternetResponse {
  /// When its Retry-After lets the source be asked again: its seconds from `now`, or its HTTP date. A day on at most,
  /// so that a wrong one never holds a source back for good.
  func retryAfter(now: Date) -> Date? {
    guard let value = header("Retry-After") else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    guard let date = TimeInterval(value).map({ now + $0 }) ?? formatter.date(from: value) else { return nil }
    return min(date, now + 24 * 3600)
  }
}
