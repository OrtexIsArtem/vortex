import Foundation
import os
import VortexCore
import VortexPlatform

/// A source's last good answers, in DataFolder/Outages/: what a relaunch shows, with its age, and what the next requests
/// ask about with If-None-Match and If-Modified-Since.
struct SavedAnswers: Codable, Equatable, Sendable {
  /// One request's answer.
  struct Answer: Codable, Equatable, Sendable {
    var url: URL
    var body: Data
    var etag: String?
    var lastModified: String?
    /// outage-data-ua's own version of the schedule: see `Source.version(of:)`.
    var version: String?
  }

  /// When the answers came: the schedule's age after a relaunch.
  var fetched: Date
  var answers: [Answer]

  func answer(_ url: URL) -> Answer? {
    answers.first { $0.url == url }
  }

  static func load(_ source: Source, files: FileClient) async -> SavedAnswers? {
    guard let data = try? await files.read(source.savedFile) else { return nil }
    return try? JSONDecoder().decode(SavedAnswers.self, from: data)
  }

  func save(_ source: Source, files: FileClient) async {
    do {
      try await files.write(JSONEncoder().encode(self), source.savedFile)
    } catch {
      logger.error("Saving \(source.savedFile.lastPathComponent, privacy: .public) failed: \(error, privacy: .public)")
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

  /// outage-data-ua's own version of what it holds: its `meta` hashes of the schedule and of the notice, read off the
  /// text without decoding the file. Its ETag changes with every run of its job; these only with the content. Nil for
  /// the other sources.
  func version(of body: Data) -> String? {
    guard case .outageDataUA = self, let text = String(data: body, encoding: .utf8),
          let meta = text.slice(from: #""meta""#, to: "}")
    else { return nil }
    let hashes = ["contentHash", "attentionHash"].compactMap { key in
      meta.range(of: "\"\(key)\"").flatMap { meta[$0.upperBound...].slice(from: "\"", to: "\"") }
    }
    return hashes.count == 2 ? hashes.joined(separator: " ") : nil
  }
}

let logger = Logger(subsystem: "io.github.ortexisartem.vortex", category: "outages")
