import ComposableArchitecture
import Foundation
import VortexCore

/// What the person chose: the region, its operator and their queue, whether possible outages show, and whether the
/// notch and a notification warn of outages; with them, the last outage warned of. Stored as JSON; an unreadable key is
/// not chosen, or takes its default.
struct OutagesSettings: Codable, Equatable, Sendable {
  /// `Region.id`.
  var region: String?
  /// `Operator.id`, of an operator in the region.
  var operatorID: String?
  /// As the operator names it: "5.1", or "7" for a group.
  var queue: String?
  /// The yellow, when the power may be off: the grid draws it, notes on Home and the tab's "or" name its times, and the
  /// warnings come before it. Off, it counts as power on everywhere.
  var showsPossibleOutages = true
  /// While the schedule says off, the notch shows until when; it flashes ten minutes before an outage.
  var showsInNotch = false
  /// A notification ten minutes before an outage.
  var notifies = false
  /// The start of the last outage warned of: one warning each, a relaunch included.
  var warnedOutage: Date?

  private enum CodingKeys: String, CodingKey {
    case region, operatorID = "operator", queue, showsPossibleOutages, showsInNotch, notifies, warnedOutage
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    region = try? container.decodeIfPresent(String.self, forKey: .region)
    operatorID = try? container.decodeIfPresent(String.self, forKey: .operatorID)
    queue = try? container.decodeIfPresent(String.self, forKey: .queue)
    // A file saved before the switch came has no key: possible outages show.
    showsPossibleOutages = (try? container.decodeIfPresent(Bool.self, forKey: .showsPossibleOutages)) ?? true
    showsInNotch = (try? container.decodeIfPresent(Bool.self, forKey: .showsInNotch)) ?? false
    notifies = (try? container.decodeIfPresent(Bool.self, forKey: .notifies)) ?? false
    warnedOutage = try? container.decodeIfPresent(Date.self, forKey: .warnedOutage)
  }

  /// The chosen operator, of the chosen region: the one whose sources rounds ask.
  var chosenOperator: Operator? {
    Region.all.first { $0.id == region }?.operators.first { $0.id == operatorID }
  }
}

extension SharedKey where Self == FileStorageKey<OutagesSettings>.Default {
  /// DataFolder/outages.json.
  static var outagesSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "outages.json")), default: OutagesSettings()]
  }
}
