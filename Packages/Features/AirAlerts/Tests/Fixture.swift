import Foundation

@testable import FeatureAirAlerts

/// What the tests read: the answers in Fixtures/, next to Tests/ (in the test target, SwiftPM would want them declared as
/// resources), and the tree and map the feature bundles, each read once.
enum Fixture {
  static let regions = try! RegionTree.bundled()
  static let map = try! UkraineMap.bundled()
  /// siren.pp.ua's alerts at 10:15:48 UTC on 2 December 2026.
  static let siren = try! Snapshot(siren: data("siren-alerts-1.json"))
  /// A few minutes after `siren` was captured.
  static let now = date("2026-12-02T10:20:00Z")

  static func data(_ name: String) throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../Fixtures/\(name)"))
  }

  static func date(_ text: String) -> Date {
    try! Date(text, strategy: .iso8601)
  }

  /// The bundled list of regions as siren.pp.ua might serve it later: with this region under a new number.
  static func list(renumbering region: (old: RegionID, new: RegionID)) throws -> Data {
    let list = String(decoding: try PollingTests.bundledRegions(), as: UTF8.self)
    return Data(list.replacing(#""regionId":"\#(region.old)""#, with: #""regionId":"\#(region.new)""#).utf8)
  }

  /// siren.pp.ua's answer listing these alerts, each `(region, type, levels, start)`, every one an entry of its own: the
  /// start is its `lastUpdate` and its levels' `createdAt`.
  static func siren(_ alerts: [(RegionID, String, [String]?, String)]) -> Data {
    let entries = alerts.map { region, type, levels, since in
      var alert: [String: Any] = ["regionId": region, "regionType": "District", "type": type, "lastUpdate": since]
      alert["activeAlertLevels"] = levels.map { $0.map { ["alertLevel": $0, "reason": "", "createdAt": since] } }
      return ["regionId": region, "regionType": "District", "regionName": "", "regionEngName": "", "lastUpdate": since, "activeAlerts": [alert]]
    }
    return try! JSONSerialization.data(withJSONObject: entries)
  }
}
