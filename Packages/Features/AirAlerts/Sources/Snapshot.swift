import Foundation

/// An alert siren.pp.ua lists as active, on the region it was declared for.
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

/// Every alert active in Ukraine at one moment. Only a fresh one, parsed in full, ever replaces the one shown; it is never
/// saved. The decoder throws at a missing or malformed field or a wrong shape rather than guess; a level or a type
/// Vortex doesn't know is no such surprise: the level reads as red, the type as an other alert.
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

  init(alerts: Set<Alert>) {
    self.alerts = alerts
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
