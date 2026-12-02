import ComposableArchitecture
import Foundation
import os
import VortexCore
import VortexPlatform

/// Air-raid alerts across Ukraine: a map by raion and the status of the person's hromada, from the official Ukraine
/// Alarm data. Stale or missing data never reads as "no alert".
@Reducer
struct AirAlertsFeature: Sendable {
  static let id: FeatureID = "airalerts"
  static let sirenURL = URL(string: "https://siren.pp.ua/")!
  static let mapDataURL = URL(string: "https://data.humdata.org/dataset/cod-ab-ukr")!

  @ObservableState
  struct State: Equatable {
    @Shared(.airAlertsSettings) var settings
    /// The official region tree and the map, read once off the main thread.
    var regions: RegionTree?
    var map: UkraineMap?
    /// The last good snapshot; nil until the first answer, as snapshots are never saved.
    var snapshot: Snapshot?
    /// How fresh the snapshot is now.
    var reading = Freshness.Reading.noData
    /// When the last good answer came: "updated 4 s ago".
    var answeredAt: Date?
    /// The time alerts are measured against: how long each has run, and which ran for a day.
    var now = Date.distantPast
    /// What the hromada picker searches for.
    var query = ""

    init() {}

    /// The person's hromada; nil until they choose one.
    var hromada: Region? {
      settings.hromada.flatMap { regions?.regions[$0] }
    }

    var hromadaStatus: PlaceStatus? {
      guard let hromada, let regions else { return nil }
      guard let snapshot else { return .unknown }
      return snapshot.status(of: hromada.id, in: regions, reading: reading, at: now)
    }

    /// What each map shape shows.
    var areas: [String: AreaState] {
      guard let map, let regions else { return [:] }
      return map.areas(snapshot, tree: regions, reading: reading, at: now)
    }

    /// The picker's results.
    var results: [Region] {
      regions?.localities(matching: query) ?? []
    }
  }

  enum Action: Equatable, Sendable {
    case start
    case loaded(RegionTree, UkraineMap)
    case queryChanged(String)
    case hromadaChosen(RegionID)
    case notchSwitched(Bool)
    case notificationsSwitched(Bool)
    case linkTapped(URL)
  }

  @Dependency(\.fileClient) var files

  init() {}

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .start:
        guard state.regions == nil else { return .none }
        return .run { send in
          await send(.loaded(try RegionTree.bundled(), try UkraineMap.bundled()))
        } catch: { error, _ in
          logger.error("Reading the bundled regions and map failed: \(error, privacy: .public)")
        }

      case let .loaded(regions, map):
        state.regions = regions
        state.map = map
        return .none

      case let .queryChanged(query):
        state.query = query
        return .none

      case let .hromadaChosen(id):
        state.$settings.withLock { $0.hromada = id }
        state.query = ""
        return .none

      case let .notchSwitched(isOn):
        state.$settings.withLock { $0.showsInNotch = isOn }
        return .none

      case let .notificationsSwitched(isOn):
        state.$settings.withLock { $0.notifies = isOn }
        return .none

      case let .linkTapped(url):
        return .run { _ in await files.open(url) }
      }
    }
  }
}

private let logger = Logger(subsystem: "io.github.ortexisartem.vortex", category: "airalerts")
