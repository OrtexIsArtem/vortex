import ComposableArchitecture
import Foundation
import VortexCore

/// What the person sets for Air Alerts. Stored as JSON; a key that can't be read falls back to its default.
struct AirAlertsSettings: Codable, Equatable, Sendable {
  /// The person's area, by its region id: an oblast, a raion or a hromada; nil until they choose. A file from before
  /// 4 December 2026 keeps it under `hromada`, which isn't read: nothing was released with that key, so the area is
  /// chosen again.
  var area: RegionID?
  /// The alert over the area shows in the notch.
  var showsInNotch = false
  /// A notification when an alert over the area starts and when it ends.
  var notifies = false
  /// The capitals' names on the tab's map and the Full widget's.
  var showsCityNames = true

  private enum CodingKeys: String, CodingKey {
    case area, showsInNotch, notifies, showsCityNames
  }

  init() {}

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    area = try? container.decodeIfPresent(RegionID.self, forKey: .area)
    showsInNotch = (try? container.decodeIfPresent(Bool.self, forKey: .showsInNotch)) ?? false
    notifies = (try? container.decodeIfPresent(Bool.self, forKey: .notifies)) ?? false
    showsCityNames = (try? container.decodeIfPresent(Bool.self, forKey: .showsCityNames)) ?? true
  }
}

extension SharedKey where Self == FileStorageKey<AirAlertsSettings>.Default {
  /// DataFolder/airalerts.json.
  static var airAlertsSettings: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "airalerts.json")), default: AirAlertsSettings()]
  }
}

/// When the region list was last checked, and its ETag, so the source can say a week later that it still holds.
struct RegionsCheck: Codable, Equatable, Sendable {
  var etag: String?
  var checkedAt: Date
}

extension SharedKey where Self == FileStorageKey<RegionsCheck?>.Default {
  /// DataFolder/AirAlerts/regions-check.json, next to the region list it speaks for.
  static var airAlertsRegionsCheck: Self {
    Self[.fileStorage(DataFolder.url.appending(path: "AirAlerts/regions-check.json")), default: nil]
  }
}
