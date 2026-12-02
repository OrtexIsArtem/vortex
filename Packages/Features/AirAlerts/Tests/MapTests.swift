import Foundation
import Testing

@testable import FeatureAirAlerts

/// The bundled map and its crosswalk to the official regions, as MapTools/generate-map.py made them.
struct MapTests {
  @Test
  func everyOfficialRaionMapsToExactlyOneShape() {
    let raions = Fixture.regions.regions.values.filter { $0.kind == .raion }
    #expect(raions.count == 122)
    for raion in raions {
      #expect(Fixture.map.shapes.count { $0.region == raion.id } == 1, "\(raion.name)")
    }
  }

  @Test
  func everyShapeMapsToAnAlertId() throws {
    let map = Fixture.map
    #expect(map.shapes.count == 139)
    for shape in map.shapes {
      let region = try #require(Fixture.regions.regions[shape.region], "\(shape.id)")
      #expect(region.kind != .hromada, "\(shape.id)")
      // An oblast's shapes lie in it: the P-code's oblast stands for the region's oblast.
      let oblast = Fixture.regions.lineage(of: region.id).last
      #expect(map.shapes.filter { $0.id.prefix(4) == shape.id.prefix(4) }.allSatisfy {
        Fixture.regions.lineage(of: $0.region).last == oblast
      }, "\(shape.id)")
    }
    // The shapes the official tree has no raion for take their oblast's alerts.
    #expect(map.shapes.filter { $0.region == "9999" }.map(\.id).sorted() == (2...20).filter { $0.isMultiple(of: 2) }
      .map { "UA01" + String(format: "%02d", $0) } + ["UA8500"])
    #expect(map.shapes.filter { $0.region == "16" }.map(\.id).sorted() == ["UA4402", "UA4404", "UA4406", "UA4408"])
    #expect(map.shapes.first { $0.id == "UA3200" }?.region == "14")
    #expect(map.shapes.first { $0.id == "UA8000" }?.region == "31")
    // The cities apart from their raions lie in a shape each.
    #expect(map.cities == ["1293": "UA6312", "564": "UA2306"])
    #expect(map.cities.values.allSatisfy { city in map.shapes.contains { $0.id == city } })
  }

  @Test
  func hromadaAlertHatchesItsRaion() {
    let since = Fixture.date("2026-12-02T10:00:00Z")
    let snapshot = Snapshot(alerts: [
      Alert(region: "351", kind: .air, level: .red, since: since),
      Alert(region: "1293", kind: .air, level: .yellow, since: since),
    ])
    let areas = Fixture.map.areas(snapshot, tree: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(areas["UA1208"] == .partial(.red))
    #expect(areas["UA6312"] == .partial(.yellow))
    #expect(areas.filter { $0.value != .calm }.count == 2)

    // An alert over the whole raion, or its oblast, fills it.
    let raion = Snapshot(alerts: snapshot.alerts.union([Alert(region: "22", kind: .air, level: .red, since: since)]))
    let filled = Fixture.map.areas(raion, tree: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(filled["UA6312"] == .alert(.red))
    #expect(filled.filter { $0.key.hasPrefix("UA63") }.values.allSatisfy { $0 == .alert(.red) })
  }

  @Test
  func mapFileStaysUnder100KB() throws {
    let url = try #require(Bundle.module.url(forResource: "ukraine", withExtension: "topojson"))
    let size = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
    #expect(size <= 100_000)
  }
}
