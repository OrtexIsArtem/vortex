import Foundation
import os
import VortexCore
import VortexPlatform

/// A source's last good answers, in DataFolder/Outages/: what a relaunch shows, with its age, and what the next requests
/// ask about with If-None-Match and If-Modified-Since. With them, how long the source asked to be left alone.
struct SavedAnswers: Codable, Equatable, Sendable {
  /// One request's answer.
  struct Answer: Codable, Equatable, Sendable {
    var url: URL
    var body: Data
    var etag: String?
    var lastModified: String?
  }

  /// When the answers came: the schedule's age after a relaunch.
  var fetched: Date
  var answers: [Answer]
  /// Until when a Retry-After asked the source not to be asked: it's skipped till then.
  var notBefore: Date?

  func answer(_ url: URL) -> Answer? {
    answers.first { $0.url == url }
  }

  static func load(_ source: Source, files: FileClient) async -> SavedAnswers? {
    guard let data = try? await files.read(source.savedFile) else { return nil }
    return try? JSONDecoder().decode(SavedAnswers.self, from: data)
  }

  /// The longest a Retry-After holds a source back, as `InternetResponse.retryAfter(now:)` reads one: a day.
  static let longestRetryAfter: TimeInterval = 24 * 3600

  /// Loads them with their wait a day from `now` at most, as no Retry-After asks for more, and saves a wait so cut: one
  /// saved while the Mac's clock ran ahead, then went back, holds the source back a day, not till then, and the cut
  /// doesn't move on with the clock.
  static func load(_ source: Source, now: Date, files: FileClient) async -> SavedAnswers? {
    guard var saved = await load(source, files: files) else { return nil }
    if let notBefore = saved.notBefore, notBefore > now + longestRetryAfter {
      saved.notBefore = now + longestRetryAfter
      await saved.save(source, files: files)
    }
    return saved
  }

  func save(_ source: Source, files: FileClient) async {
    do {
      try await files.write(JSONEncoder().encode(self), source.savedFile)
    } catch {
      logger.error("Saving \(source.savedFile.lastPathComponent, privacy: .public) failed: \(error, privacy: .public)")
    }
  }

  /// Removes a source's answers, which no round reads any more, but keeps a Retry-After's time till it passes: the
  /// source, asked again by a region or operator chosen again, waits it out still.
  static func remove(_ source: Source, now: Date, files: FileClient) async {
    if let notBefore = await load(source, now: now, files: files)?.notBefore, now < notBefore {
      await SavedAnswers(fetched: .distantPast, answers: [], notBefore: notBefore).save(source, files: files)
    } else {
      await files.remove(source.savedFile)
    }
  }
}

extension Source {
  /// Where its last good answers are kept.
  var savedFile: URL {
    let name = switch self {
    case let .yasno(region, dso): "yasno-\(region)-\(dso)"
    case let .outageDataUA(file): "outage-data-ua-\(file)"
    case let .oeOutageData(file): "oe-outage-data-\(file)"
    case .poe: "poe"
    case .prykarpattia: "prykarpattia"
    case .ztoe: "ztoe"
    case .roe: "roe"
    case .chernivtsi: "chernivtsi"
    case .mykolaiv: "mykolaiv"
    case let .svitlobot(region): "svitlobot-\(region)"
    }
    return DataFolder.url.appending(path: "Outages/\(name).json")
  }
}

let logger = Logger(subsystem: "io.github.ortexisartem.vortex", category: "outages")
