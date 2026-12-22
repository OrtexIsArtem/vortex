import ComposableArchitecture
import Foundation
import VortexCore

/// What the person sets for Agents. Stored as JSON; an unreadable key falls back to its default.
struct AgentsSettings: Codable, Equatable, Sendable {
  /// The finished tasks the notch tells of.
  enum FinishedTasks: String, Codable, CaseIterable, Sendable {
    case overAMinute, all, none

    func includes(_ duration: Duration) -> Bool {
      switch self {
      case .overAMinute: duration >= .seconds(60)
      case .all: true
      case .none: false
      }
    }
  }

  var finishedTasks = FinishedTasks.overAMinute

  private enum CodingKeys: String, CodingKey {
    case finishedTasks
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    finishedTasks = (try? container.decodeIfPresent(FinishedTasks.self, forKey: .finishedTasks)) ?? .overAMinute
  }
}

extension SharedKey where Self == FileStorageKey<AgentsSettings>.Default {
  /// DataFolder/agents.json.
  static var agentsSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "agents.json")), default: AgentsSettings()]
  }
}
