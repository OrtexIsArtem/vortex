import Foundation

/// An alert a source lists as active, on the region it was declared for.
struct Alert: Hashable, Sendable {
  enum Kind: Hashable, Sendable, CaseIterable {
    case air
    case artillery
    case urbanFights
    case chemical
    case nuclear
    /// One the source calls unknown, or one Vortex doesn't know: "Other alert", a badge like the other kinds.
    case unknown
  }

  /// Red outranks yellow.
  enum Level: Hashable, Sendable, Comparable {
    case yellow
    case red
  }

  let region: RegionID
  let kind: Kind
  /// Means something for an air alert only. Both levels at once, no level, or a level Vortex doesn't know is red.
  let level: Level
  let since: Date
}

/// Every alert active in Ukraine at one moment, from one source. Only a fresh one, parsed in full, ever replaces the one
/// shown; it is never saved. Both decoders throw at a missing or malformed field or a wrong shape rather than guess; a
/// level or a type Vortex doesn't know is no such surprise: the level reads as red, the type as an other alert.
struct Snapshot: Equatable, Sendable {
  var alerts: Set<Alert>

  /// `GET https://siren.pp.ua/api/v3/alerts`: an entry for each region with alerts of its own, listing them and, for a
  /// hromada, its raion's and oblast's again. An alert starts when its level was declared, the level's `createdAt`: its
  /// `lastUpdate` moves on while it runs, and stands in only without one.
  init(siren json: Data) throws {
    struct Entry: Decodable {
      let activeAlerts: [Item]
    }
    struct Item: Decodable {
      let regionId: RegionID
      let type: String
      let lastUpdate: Date
      let activeAlertLevels: [LevelItem]?
    }
    struct LevelItem: Decodable {
      let alertLevel: String
      let createdAt: Date?
    }
    let kinds: [String: Alert.Kind] = [
      "AIR": .air, "ARTILLERY": .artillery, "URBAN_FIGHTS": .urbanFights, "CHEMICAL": .chemical, "NUCLEAR": .nuclear,
    ]
    let entries = try Self.decoder.decode([Entry].self, from: json)
    alerts = try Set(entries.flatMap(\.activeAlerts).map { item in
      let levels = item.activeAlertLevels ?? []
      let level = Self.level(levels.map(\.alertLevel))
      return Alert(
        region: try Self.region(item.regionId),
        kind: kinds[item.type] ?? .unknown,
        level: level,
        since: levels.filter { Self.level([$0.alertLevel]) == level }.compactMap(\.createdAt).min() ?? item.lastUpdate
      )
    })
  }

  /// `GET https://api.alerts.in.ua/v1/alerts/active.json`: one entry per alert. Its location ids are the official
  /// region ids, but for Crimea's 29 and Sevastopol's 30: the official tree knows both as Crimea, 9999.
  init(alertsInUA json: Data) throws {
    struct Root: Decodable {
      let alerts: [Item]
    }
    struct Item: Decodable {
      let locationUid: RegionID
      let alertType: String
      let alertLevel: String?
      let startedAt: Date
    }
    let kinds: [String: Alert.Kind] = [
      "air_raid": .air, "artillery_shelling": .artillery, "urban_fights": .urbanFights, "chemical": .chemical,
      "nuclear": .nuclear,
    ]
    let crimea: [RegionID: RegionID] = ["29": "9999", "30": "9999"]
    let decoder = Self.decoder
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    alerts = try Set(decoder.decode(Root.self, from: json).alerts.map { item in
      let region = try Self.region(item.locationUid)
      return Alert(
        region: crimea[region] ?? region,
        kind: kinds[item.alertType] ?? .unknown,
        level: Self.level(item.alertLevel.map { [$0] } ?? []),
        since: item.startedAt
      )
    })
  }

  init(alerts: Set<Alert>) {
    self.alerts = alerts
  }

  /// The alerts on regions the tree knows: alerts.in.ua lists cities of its own, 5000 + the hromada's id, beside their
  /// hromadas' alerts.
  func known(in tree: RegionTree) -> Snapshot {
    Snapshot(alerts: alerts.filter { tree.regions[$0.region] != nil })
  }

  /// Yellow only when every level named is yellow.
  private static func level(_ names: [String]) -> Alert.Level {
    !names.isEmpty && names.allSatisfy { $0.lowercased() == "yellow" } ? .yellow : .red
  }

  private static func region(_ id: RegionID) throws -> RegionID {
    guard !id.isEmpty else { throw Self.unexpected("empty region id") }
    return id
  }

  private static func unexpected(_ what: String) -> Error {
    DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Unexpected \(what)"))
  }

  /// Times in ISO 8601, with fractions of a second or without.
  private static var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      guard let date = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
        ?? (try? Date.ISO8601FormatStyle().parse(text))
      else { throw Self.unexpected("time \(text)") }
      return date
    }
    return decoder
  }
}
