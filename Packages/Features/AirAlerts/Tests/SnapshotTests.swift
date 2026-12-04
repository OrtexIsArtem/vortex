import Foundation
import Testing

@testable import FeatureAirAlerts

/// The decoder fills the model from siren.pp.ua's answer.
struct SnapshotTests {
  @Test(arguments: [("siren-alerts-1.json", 43), ("siren-alerts-2.json", 42), ("siren-20261202T231427Z.json", 30)])
  func sirenFixtureDecodesEveryActiveAlert(fixture: String, distinct: Int) throws {
    let data = try Fixture.data(fixture)
    // Every alert in the answer, by region and type; a hromada's entry repeats its raion's, and the repeat is one alert.
    let entries = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    let listed = Set(entries.flatMap { ($0["activeAlerts"] as? [[String: Any]]) ?? [] }.map {
      "\($0["regionId"] ?? "") \($0["type"] ?? "")"
    })
    let snapshot = try Snapshot(siren: data)
    #expect(Set(snapshot.alerts.map { "\($0.region) \(String(describing: $0.kind).sirenType)" }) == listed)
    #expect(snapshot.alerts.count == distinct)
    #expect(snapshot.alerts.contains(Alert(region: "9999", kind: .air, level: .red, since: Fixture.date("2022-12-10T22:22:00Z"))))
  }

  @Test
  func sirenFixturesKeepEachAlertsLevelAndStart() throws {
    let morning = Fixture.siren
    let poltava = try #require(morning.alerts.first { $0.region == "109" })
    #expect(poltava.kind == .air && poltava.level == .yellow)
    #expect(abs(poltava.since.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z")) - 0.642451) < 0.001)
    #expect(Set(morning.alerts.filter { $0.region == "1313" }.map(\.kind)) == [.artillery, .urbanFights])

    // 46 minutes later Poltava raion's alert ran on, though its lastUpdate had moved, and the oblast's other raions were
    // under one too.
    let later = try Snapshot(siren: Fixture.data("siren-alerts-2.json"))
    let raions = later.alerts.filter { ["106", "107", "108", "109"].contains($0.region) }
    #expect(raions.count == 4 && raions.allSatisfy { $0.kind == .air && $0.level == .yellow })
    let status = later.status(of: "1060", in: Fixture.regions, reading: .live, at: Fixture.date("2026-12-02T11:02:00Z"))
    #expect(status.air == .alert(.yellow))
    #expect(status.since.map { abs($0.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z"))) < 1 } == true)
  }

  /// An alert starts when its level was declared, the level's `createdAt`: siren.pp.ua moves an alert's `lastUpdate` on
  /// while it runs, hours on in these entries of both captures, 35 minutes on for Poltava raion's (109) in the second.
  /// Without a `createdAt`, its `lastUpdate`.
  @Test(arguments: ["siren-alerts-1.json", "siren-alerts-2.json"])
  func anAlertStartsWhenItsLevelWasDeclared(fixture: String) throws {
    let snapshot = try Snapshot(siren: Fixture.data(fixture))
    let declared = [
      "16": "2026-11-01T22:11:31.582527Z", "48": "2026-12-01T20:53:54.55818Z", "353": "2026-09-17T10:06:09.751296Z",
      "356": "2026-09-17T10:06:55.083779Z", "109": "2026-12-02T10:15:22.642451Z",
    ]
    for (region, createdAt) in declared {
      let alert = try #require(snapshot.alerts.first { $0.region == region && $0.kind == .air })
      let start = try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(createdAt)
      #expect(abs(alert.since.timeIntervalSince(start)) < 0.001, "\(region)")
    }

    let noCreatedAt = Data(#"[{"activeAlerts": [{"regionId": "109", "type": "AIR", "lastUpdate": "2026-12-02T10:15:00Z", "activeAlertLevels": [{"alertLevel": "Yellow"}]}]}]"#.utf8)
    #expect(try Snapshot(siren: noCreatedAt).alerts.map(\.since) == [Fixture.date("2026-12-02T10:15:00Z")])
    let noLevel = try Snapshot(siren: Fixture.siren([("109", "AIR", nil, "2026-12-02T10:15:00Z")]))
    #expect(noLevel.alerts.map(\.since) == [Fixture.date("2026-12-02T10:15:00Z")])
  }

  @Test
  func aMalformedAnswerIsAnErrorNotAGuess() {
    // A malformed field, a missing one, a wrong shape.
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("109", "AIR", ["Red"], "yesterday")])) }
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("", "AIR", ["Red"], "2026-12-02T10:15:00Z")])) }
    #expect(throws: (any Error).self) {
      try Snapshot(siren: Data(#"[{"activeAlerts": [{"regionId": "109", "lastUpdate": "2026-12-02T10:15:00Z"}]}]"#.utf8))
    }
    #expect(throws: (any Error).self) {
      try Snapshot(siren: Data(#"[{"activeAlerts": [{"regionId": 109, "type": "AIR", "lastUpdate": "2026-12-02T10:15:00Z"}]}]"#.utf8))
    }
    #expect(throws: (any Error).self) { try Snapshot(siren: Data(#"{"alerts": []}"#.utf8)) }
  }

  @Test
  func unknownAlertTypeShowsAsOtherAndNeverFillsTheMap() throws {
    let since = "2026-12-02T10:15:00Z"
    let snapshot = try Snapshot(siren: Fixture.siren([("109", "BALLOONS", ["Yellow"], since), ("140", "UNKNOWN", nil, since)]))
    #expect(snapshot.alerts.allSatisfy { $0.kind == .unknown } && snapshot.alerts.count == 2)

    // A badge on Poltava's hromada and an item in the list, as the other kinds are: never a fill, never yellow.
    let poltava = snapshot.status(of: "1060", in: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(poltava == PlaceStatus(air: .calm, since: nil, others: [.unknown]))
    #expect(snapshot.list(at: Fixture.now).contains { $0.region == "109" && $0.kind == .unknown })
    #expect(snapshot.alerts.allSatisfy { $0.airLevel(at: Fixture.now) == nil })
    let areas = Fixture.map.areas(snapshot, tree: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(areas.values.allSatisfy { $0 == .calm })
  }
}

extension String {
  /// siren.pp.ua's name for a kind, as `Alert.Kind` prints it.
  fileprivate var sirenType: String {
    ["air": "AIR", "artillery": "ARTILLERY", "urbanFights": "URBAN_FIGHTS", "chemical": "CHEMICAL", "nuclear": "NUCLEAR", "unknown": "UNKNOWN"][self] ?? self
  }
}
