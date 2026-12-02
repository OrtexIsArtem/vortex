import Foundation

/// An official Ukraine Alarm region id, as the sources write it: "19" for Poltava oblast, "1060" for Poltava's hromada.
typealias RegionID = String

/// A place in the official region tree.
struct Region: Equatable, Sendable, Identifiable {
  enum Kind: Equatable, Sendable {
    /// An oblast, or a place the tree keeps apart at the top: Kyiv, Kharkiv, Zaporizhzhia and Crimea.
    case oblast
    case raion
    case hromada
  }

  let id: RegionID
  let kind: Kind
  let parent: RegionID?
  /// In Ukrainian, as the source writes it: «м. Полтава та Полтавська територіальна громада».
  let name: String
  /// The source's English name, or else the official transliteration of `name`.
  let englishName: String
}

/// The official Ukraine Alarm region tree: oblasts, their raions and the raions' hromadas, 1,605 places. The feature
/// bundles a copy of `GET https://siren.pp.ua/api/v3/regions` (Resources/regions.json).
struct RegionTree: Equatable, Sendable {
  let regions: [RegionID: Region]
  /// The places a person can call theirs, in Ukrainian order: every hromada, and the places that have none (Kyiv,
  /// Kharkiv, Zaporizhzhia and Crimea).
  let localities: [Region]

  init(json: Data) throws {
    var regions: [RegionID: Region] = [:]
    func add(_ node: Node, parent: RegionID?) throws {
      guard let kind = Node.kinds[node.regionType], !node.regionId.isEmpty else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Region \(node.regionId) of type \(node.regionType)"))
      }
      // Each id once: then every region's parent is the one it is listed under, so it is present, and no lineage loops.
      guard regions[node.regionId] == nil else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Region \(node.regionId) listed twice"))
      }
      let english = node.regionEngName.flatMap { $0.isEmpty ? nil : $0 } ?? Transliteration.latin(node.regionName)
      regions[node.regionId] = Region(id: node.regionId, kind: kind, parent: parent, name: node.regionName, englishName: english)
      for child in node.regionChildIds ?? [] {
        try add(child, parent: node.regionId)
      }
    }
    for state in try JSONDecoder().decode(Root.self, from: json).states where state.regionId != Self.testRegion {
      try add(state, parent: nil)
    }
    guard !regions.isEmpty else {
      throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No regions"))
    }
    let parents = Set(regions.values.compactMap(\.parent))
    self.regions = regions
    localities = regions.values
      .filter { !parents.contains($0.id) && $0.kind != .raion }
      .sorted { a, b in
        // Hromadas of one name in different oblasts keep one order.
        switch a.name.compare(b.name, options: .caseInsensitive, locale: Self.ukrainian) {
        case .orderedSame: a.id < b.id
        case let order: order == .orderedAscending
        }
      }
  }

  /// The tree the feature ships.
  static func bundled() throws -> RegionTree {
    guard let url = Bundle.module.url(forResource: "regions", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try RegionTree(json: Data(contentsOf: url))
  }

  /// The region and the regions above it: a hromada, its raion and its oblast.
  func lineage(of id: RegionID) -> [RegionID] {
    var lineage = [id]
    while let parent = regions[lineage[lineage.count - 1]]?.parent {
      lineage.append(parent)
    }
    return lineage
  }

  /// Localities whose Ukrainian or English name holds `query`, in any case and with any apostrophe: «камʼянське» and
  /// "kamianske" both find «Кам’янське».
  func localities(matching query: String) -> [Region] {
    let query = Self.searchable(query.trimmingCharacters(in: .whitespaces))
    guard !query.isEmpty else { return localities }
    return localities.filter { Self.searchable($0.name).contains(query) || Self.searchable($0.englishName).contains(query) }
  }

  /// "Тестовий регіон", which the source lists among the oblasts.
  private static let testRegion: RegionID = "0"
  private static let ukrainian = Locale(identifier: "uk")

  private static func searchable(_ text: String) -> String {
    String(text.lowercased().map { $0 == "\u{2019}" || $0 == "\u{02BC}" ? "'" : $0 })
  }

  private struct Root: Decodable {
    let states: [Node]
  }

  private struct Node: Decodable {
    static let kinds: [String: Region.Kind] = ["State": .oblast, "District": .raion, "Community": .hromada]

    let regionId: RegionID
    let regionName: String
    let regionType: String
    let regionEngName: String?
    let regionChildIds: [Node]?
  }
}
