import ComposableArchitecture
import Foundation
import VortexCore

/// What the person sets for Air Alerts. Stored as JSON; a key that can't be read falls back to its default.
struct AirAlertsSettings: Codable, Equatable, Sendable {
  /// The person's hromada, or Kyiv, Kharkiv, Zaporizhzhia or Crimea; nil until they choose.
  var hromada: RegionID?
  /// The alert over the hromada shows in the notch.
  var showsInNotch = false
  /// A notification when an alert over the hromada starts and when it ends.
  var notifies = false

  private enum CodingKeys: String, CodingKey {
    case hromada, showsInNotch, notifies
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    hromada = try? container.decodeIfPresent(RegionID.self, forKey: .hromada)
    showsInNotch = (try? container.decodeIfPresent(Bool.self, forKey: .showsInNotch)) ?? false
    notifies = (try? container.decodeIfPresent(Bool.self, forKey: .notifies)) ?? false
  }
}

extension SharedKey where Self == FileStorageKey<AirAlertsSettings>.Default {
  /// DataFolder/airalerts.json.
  static var airAlertsSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "airalerts.json")), default: AirAlertsSettings()]
  }
}
