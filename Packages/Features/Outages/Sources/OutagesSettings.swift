import ComposableArchitecture
import Foundation
import VortexCore

/// What the person chose: the region, its operator and their queue, and whether the notch and a notification warn of
/// outages; with them, the last outage warned of. Stored as JSON; an unreadable key is not chosen, or off.
struct OutagesSettings: Codable, Equatable, Sendable {
  /// `Region.id`.
  var region: String?
  /// `Operator.id`, of an operator in the region.
  var operatorID: String?
  /// As the operator names it: "5.1", or "7" for a group.
  var queue: String?
  /// While the schedule says off, the notch shows until when; it flashes ten minutes before an outage.
  var showsInNotch = false
  /// A notification ten minutes before an outage.
  var notifies = false
  /// The start of the last outage warned of: one warning each, a relaunch included.
  var warnedOutage: Date?

  private enum CodingKeys: String, CodingKey {
    case region, operatorID = "operator", queue, showsInNotch, notifies, warnedOutage
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    region = try? container.decodeIfPresent(String.self, forKey: .region)
    operatorID = try? container.decodeIfPresent(String.self, forKey: .operatorID)
    queue = try? container.decodeIfPresent(String.self, forKey: .queue)
    showsInNotch = (try? container.decodeIfPresent(Bool.self, forKey: .showsInNotch)) ?? false
    notifies = (try? container.decodeIfPresent(Bool.self, forKey: .notifies)) ?? false
    warnedOutage = try? container.decodeIfPresent(Date.self, forKey: .warnedOutage)
  }
}

extension SharedKey where Self == FileStorageKey<OutagesSettings>.Default {
  /// DataFolder/outages.json.
  static var outagesSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "outages.json")), default: OutagesSettings()]
  }
}
