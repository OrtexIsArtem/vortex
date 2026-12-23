import ComposableArchitecture
import Foundation
import VortexCore

/// What the person sets for Agents. Stored as JSON; an unreadable key falls back to its default.
struct AgentsSettings: Codable, Equatable, Sendable {
  /// The finished tasks the notch tells of, by how long they took.
  enum FinishedTasks: String, Codable, CaseIterable, Sendable {
    case any, over1Minute, over5Minutes, over10Minutes, never

    func includes(_ duration: Duration) -> Bool {
      switch self {
      case .any: true
      case .over1Minute: duration >= .seconds(60)
      case .over5Minutes: duration >= .seconds(5 * 60)
      case .over10Minutes: duration >= .seconds(10 * 60)
      case .never: false
      }
    }
  }

  /// Vortex's plugin is in Claude Code, as last seen.
  var isConnected = false
  /// Vortex took it out itself as the feature was removed: it comes back with the feature.
  var isTakenAway = false
  var finishedTasks = FinishedTasks.over5Minutes
  /// The account's two limits, each with its last number.
  var fiveHour = Limit(threshold: 70)
  var week = Limit(threshold: 90)

  private enum CodingKeys: String, CodingKey {
    case isConnected, isTakenAway, finishedTasks, fiveHour, week
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    isConnected = (try? container.decodeIfPresent(Bool.self, forKey: .isConnected)) ?? false
    isTakenAway = (try? container.decodeIfPresent(Bool.self, forKey: .isTakenAway)) ?? false
    finishedTasks = (try? container.decodeIfPresent(FinishedTasks.self, forKey: .finishedTasks)) ?? finishedTasks
    fiveHour = (try? container.decodeIfPresent(Limit.self, forKey: .fiveHour)) ?? fiveHour
    week = (try? container.decodeIfPresent(Limit.self, forKey: .week)) ?? week
  }
}

extension SharedKey where Self == FileStorageKey<AgentsSettings>.Default {
  /// DataFolder/agents.json.
  static var agentsSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "agents.json")), default: AgentsSettings()]
  }
}
