import ComposableArchitecture
import Foundation
import VortexCore

/// What the person chose: the region, its operator and their queue. Stored as JSON; an unreadable key is not chosen.
struct OutagesSettings: Codable, Equatable, Sendable {
  /// `Region.id`.
  var region: String?
  /// `Operator.id`, of an operator in the region.
  var operatorID: String?
  /// As the operator names it: "5.1", or "7" for a group.
  var queue: String?

  private enum CodingKeys: String, CodingKey {
    case region, operatorID = "operator", queue
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    region = try? container.decodeIfPresent(String.self, forKey: .region)
    operatorID = try? container.decodeIfPresent(String.self, forKey: .operatorID)
    queue = try? container.decodeIfPresent(String.self, forKey: .queue)
  }
}

extension SharedKey where Self == FileStorageKey<OutagesSettings>.Default {
  /// DataFolder/outages.json.
  static var outagesSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "outages.json")), default: OutagesSettings()]
  }
}
