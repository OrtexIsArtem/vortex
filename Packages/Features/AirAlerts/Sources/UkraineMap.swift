import Foundation
import SwiftUI

/// Ukraine by raion: each shape with the official region it stands for, and the borders between shapes, each kind
/// stroked once. In the map's own units, projected and y down. MapTools makes the files it reads, Resources/Map/.
struct UkraineMap: Equatable, Sendable {
  struct Shape: Equatable, Sendable {
    /// Its COD-AB P-code, "UA5308"; the first four characters are its oblast's.
    let id: String
    /// The official region whose alerts cover all of it: its raion, or its oblast when the tree has no raion for it.
    let region: RegionID
    let path: Path
  }

  let shapes: [Shape]
  /// Cities the official tree keeps apart from their raion, Kharkiv and Zaporizhzhia, by the shape they lie in.
  let cities: [RegionID: String]
  /// Between raions of one oblast.
  let raionBorders: Path
  /// Between oblasts.
  let oblastBorders: Path
  /// The country's border and coast.
  let outline: Path
  let bounds: CGRect

  /// `topoJSON` holds the shapes, `crosswalk` the region of each.
  init(topoJSON: Data, crosswalk: Data) throws {
    let topology = try JSONDecoder().decode(Topology.self, from: topoJSON)
    let regions = try JSONDecoder().decode(Crosswalk.self, from: crosswalk)
    guard let geometries = topology.objects["raions"]?.geometries, topology.transform.scale.count == 2,
          topology.transform.translate.count == 2
    else { throw Self.unexpected("topology") }

    // Arcs are quantized and delta-encoded: each point is the sum of the steps so far, then scaled and moved. A few
    // steps aren't whole: the points mapshaper adds where it mends a crossing.
    let (scale, translate) = (topology.transform.scale, topology.transform.translate)
    let arcs = try topology.arcs.map { steps in
      var (x, y) = (0.0, 0.0)
      return try steps.map { step in
        guard step.count >= 2 else { throw Self.unexpected("arc") }
        (x, y) = (x + step[0], y + step[1])
        return CGPoint(x: x * scale[0] + translate[0], y: -(y * scale[1] + translate[1]))
      }
    }
    func points(_ index: Int) throws -> [CGPoint] {
      let arc = index < 0 ? ~index : index
      guard arcs.indices.contains(arc) else { throw Self.unexpected("arc \(index)") }
      return index < 0 ? arcs[arc].reversed() : arcs[arc]
    }

    var users: [Int: [String]] = [:]
    shapes = try geometries.map { geometry in
      guard let region = regions.shapes[geometry.id] else { throw Self.unexpected("shape \(geometry.id)") }
      var path = Path()
      for ring in geometry.polygons.joined() {
        for (position, index) in ring.enumerated() {
          let points = try points(index)
          guard let first = points.first else { continue }
          if position == 0 {
            path.move(to: first)
          } else {
            path.addLine(to: first)
          }
          for point in points.dropFirst() { path.addLine(to: point) }
          users[index < 0 ? ~index : index, default: []].append(geometry.id)
        }
        path.closeSubpath()
      }
      return Shape(id: geometry.id, region: region, path: path)
    }
    guard Set(shapes.map(\.id)).count == shapes.count else { throw Self.unexpected("shape listed twice") }
    cities = regions.cities

    var (raionBorders, oblastBorders, outline) = (Path(), Path(), Path())
    // In the arcs' order, so the same file always makes the same paths.
    for (arc, owners) in users.sorted(by: { $0.key < $1.key }) {
      let points = arcs[arc]
      guard let first = points.first else { continue }
      let oblasts = Set(owners.map { $0.prefix(4) })
      var line = Path()
      line.move(to: first)
      for point in points.dropFirst() { line.addLine(to: point) }
      if owners.count == 1 {
        outline.addPath(line)
      } else if oblasts.count > 1 {
        oblastBorders.addPath(line)
      } else {
        raionBorders.addPath(line)
      }
    }
    self.raionBorders = raionBorders
    self.oblastBorders = oblastBorders
    self.outline = outline
    bounds = outline.boundingRect
  }

  /// The map the feature ships.
  static func bundled() throws -> UkraineMap {
    guard let shapes = Bundle.module.url(forResource: "ukraine", withExtension: "topojson"),
          let crosswalk = Bundle.module.url(forResource: "crosswalk", withExtension: "json")
    else { throw CocoaError(.fileNoSuchFile) }
    return try UkraineMap(topoJSON: Data(contentsOf: shapes), crosswalk: Data(contentsOf: crosswalk))
  }

  /// What each shape shows, by its id: the air alerts on its region and the regions above it fill it; those on a
  /// hromada or a city inside it hatch it; then as `reading` allows. A shape whose region the tree no longer knows, a
  /// raion renumbered since the map was made, is unknown: its alerts can't be told.
  func areas(_ snapshot: Snapshot?, tree: RegionTree, reading: Freshness.Reading, at now: Date) -> [String: AreaState] {
    var levels: [RegionID: AirLevel] = [:]
    for alert in snapshot?.alerts ?? [] {
      if let level = alert.airLevel(at: now) { levels[alert.region] = max(levels[alert.region] ?? level, level) }
    }
    var hromadasByRaion: [RegionID: AirLevel] = [:]
    var citiesByShape: [String: AirLevel] = [:]
    for (region, level) in levels {
      if let place = tree.regions[region], place.kind == .hromada, let raion = place.parent {
        hromadasByRaion[raion] = max(hromadasByRaion[raion] ?? level, level)
      } else if let shape = cities[region] {
        citiesByShape[shape] = max(citiesByShape[shape] ?? level, level)
      }
    }
    return Dictionary(uniqueKeysWithValues: shapes.map { shape in
      let whole = tree.lineage(of: shape.region).compactMap { levels[$0] }.max()
      let part = [hromadasByRaion[shape.region], citiesByShape[shape.id]].compactMap { $0 }.max()
      let state = whole.map(AreaState.alert) ?? part.map(AreaState.partial) ?? .calm
      return (shape.id, snapshot == nil || tree.regions[shape.region] == nil ? .unknown : state.read(reading))
    })
  }

  private static func unexpected(_ what: String) -> Error {
    DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Unexpected \(what)"))
  }

  private struct Topology: Decodable {
    struct Transform: Decodable {
      let scale: [Double]
      let translate: [Double]
    }

    struct Collection: Decodable {
      let geometries: [Geometry]
    }

    /// A polygon's or a multipolygon's arcs, as polygons of rings of arc indices; a negative index is the arc ~i reversed.
    struct Geometry: Decodable {
      let id: String
      let polygons: [[[Int]]]

      private enum CodingKeys: String, CodingKey {
        case id, type, arcs
      }

      init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        switch try container.decode(String.self, forKey: .type) {
        case "Polygon": polygons = [try container.decode([[Int]].self, forKey: .arcs)]
        case "MultiPolygon": polygons = try container.decode([[[Int]]].self, forKey: .arcs)
        case let type: throw UkraineMap.unexpected("geometry \(type)")
        }
      }
    }

    let transform: Transform
    let arcs: [[[Double]]]
    let objects: [String: Collection]
  }

  private struct Crosswalk: Decodable {
    let shapes: [String: RegionID]
    let cities: [RegionID: String]
  }
}
