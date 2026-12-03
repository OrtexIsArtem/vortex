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

  /// The cities the map names: Kyiv, the 23 other oblast centres, Simferopol and Sevastopol, each on land, with the
  /// English name of the official transliteration.
  @Test
  func theMapNamesTheCapitals() {
    let capitals = Fixture.map.capitals
    #expect(capitals.count == 26)
    let names = Dictionary(capitals.map { ($0.name, $0.englishName) }) { first, _ in first }
    #expect(names == [
      "Київ": "Kyiv", "Вінниця": "Vinnytsia", "Луцьк": "Lutsk", "Дніпро": "Dnipro", "Донецьк": "Donetsk",
      "Житомир": "Zhytomyr", "Ужгород": "Uzhhorod", "Запоріжжя": "Zaporizhzhia", "Івано-Франківськ": "Ivano-Frankivsk",
      "Кропивницький": "Kropyvnytskyi", "Луганськ": "Luhansk", "Львів": "Lviv", "Миколаїв": "Mykolaiv", "Одеса": "Odesa",
      "Полтава": "Poltava", "Рівне": "Rivne", "Суми": "Sumy", "Тернопіль": "Ternopil", "Харків": "Kharkiv",
      "Херсон": "Kherson", "Хмельницький": "Khmelnytskyi", "Черкаси": "Cherkasy", "Чернівці": "Chernivtsi",
      "Чернігів": "Chernihiv", "Сімферополь": "Simferopol", "Севастополь": "Sevastopol",
    ])
    for capital in capitals {
      #expect(Fixture.map.bounds.contains(capital.point), "\(capital.name)")
      // Inside a shape: the simplified coast left Sevastopol and Odesa on land.
      #expect(Fixture.map.shapes.contains { $0.path.contains(capital.point) }, "\(capital.name)")
    }
    // The easternmost name goes left of its dot, staying on the map.
    #expect(capitals.first { $0.name == "Луганськ" }?.side == .left)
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

  /// siren.pp.ua renumbers Poltava raion, 109 to 9109, and the refreshed list says so: its alerts reach Poltava's
  /// hromada, but the map's shape still names 109, which the tree no longer knows. That shape reads unknown, never calm,
  /// even under the oblast's alert.
  @Test
  func aRenumberedRaionsShapeIsUnknownNeverCalm() throws {
    var root = try #require(try JSONSerialization.jsonObject(with: PollingTests.bundledRegions()) as? [String: Any])
    var states = try #require(root["states"] as? [[String: Any]])
    let poltava = try #require(states.firstIndex { $0["regionId"] as? String == "19" })
    var raions = try #require(states[poltava]["regionChildIds"] as? [[String: Any]])
    let raion = try #require(raions.firstIndex { $0["regionId"] as? String == "109" })
    raions[raion]["regionId"] = "9109"
    states[poltava]["regionChildIds"] = raions
    root["states"] = states
    let tree = try RegionTree(json: JSONSerialization.data(withJSONObject: root))
    let since = Fixture.date("2026-12-02T10:15:00Z")

    let raionAlert = Snapshot(alerts: [Alert(region: "9109", kind: .air, level: .red, since: since)])
    #expect(raionAlert.status(of: "1060", in: tree, reading: .live, at: Fixture.now).air == .alert(.red))
    #expect(Fixture.map.areas(raionAlert, tree: tree, reading: .live, at: Fixture.now)["UA5308"] == .unknown)

    let oblastAlert = Snapshot(alerts: [Alert(region: "19", kind: .air, level: .red, since: since)])
    let areas = Fixture.map.areas(oblastAlert, tree: tree, reading: .live, at: Fixture.now)
    #expect(areas["UA5308"] == .unknown)
    #expect(["UA5302", "UA5304", "UA5306"].allSatisfy { areas[$0] == .alert(.red) })
  }

  @Test
  func mapFileStaysUnder100KB() throws {
    let url = try #require(Bundle.module.url(forResource: "ukraine", withExtension: "topojson"))
    let size = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
    #expect(size <= 100_000)
  }
}
