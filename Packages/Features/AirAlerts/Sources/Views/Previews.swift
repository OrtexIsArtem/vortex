#if DEBUG
  import ComposableArchitecture
  import SwiftUI
  import VortexCore

  extension Snapshot {
    /// The alerts siren.pp.ua listed at 10:15 UTC on 2 December 2026 (Fixtures/siren-alerts-1.json): yellow over
    /// Poltava raion, red over Kharkiv, Zaporizhzhia and Donetsk, a hromada's alert in Nikopol, artillery in Vovchansk,
    /// and the alerts of a day or more over Crimea and Luhansk oblast.
    static let preview: Snapshot = {
      let alerts: [(RegionID, Alert.Kind, Alert.Level, String)] = [
        ("9999", .air, .red, "2022-12-10T22:22:00Z"), ("16", .air, .red, "2026-11-02T02:06:00Z"),
        ("1313", .artillery, .red, "2024-05-20T09:31:37Z"), ("1313", .urbanFights, .red, "2024-05-20T09:31:41Z"),
        ("1284", .air, .red, "2026-03-10T14:01:38Z"), ("353", .air, .yellow, "2026-09-17T12:19:54Z"),
        ("349", .artillery, .red, "2026-11-03T06:38:00Z"), ("48", .air, .red, "2026-12-01T23:09:00Z"),
        ("141", .air, .yellow, "2026-12-02T03:53:00Z"), ("144", .air, .yellow, "2026-12-02T03:55:00Z"),
        ("140", .air, .yellow, "2026-12-02T04:52:00Z"), ("53", .air, .red, "2026-12-02T04:59:00Z"),
        ("55", .air, .red, "2026-12-02T04:59:00Z"), ("49", .air, .red, "2026-12-02T04:59:00Z"),
        ("54", .air, .red, "2026-12-02T04:59:00Z"), ("56", .air, .red, "2026-12-02T04:59:00Z"),
        ("52", .air, .red, "2026-12-02T04:59:00Z"), ("51", .air, .red, "2026-12-02T04:59:00Z"),
        ("50", .air, .red, "2026-12-02T04:59:00Z"), ("351", .air, .red, "2026-12-02T08:09:00Z"),
        ("145", .air, .red, "2026-12-02T09:02:00Z"), ("146", .air, .red, "2026-12-02T09:02:00Z"),
        ("149", .air, .red, "2026-12-02T09:02:00Z"), ("147", .air, .red, "2026-12-02T09:02:00Z"),
        ("148", .air, .red, "2026-12-02T09:02:00Z"), ("564", .air, .red, "2026-12-02T09:02:00Z"),
        ("123", .air, .red, "2026-12-02T09:47:00Z"), ("74", .air, .yellow, "2026-12-02T09:47:00Z"),
        ("125", .air, .red, "2026-12-02T09:52:00Z"), ("43", .air, .red, "2026-12-02T10:02:00Z"),
        ("44", .air, .red, "2026-12-02T10:02:00Z"), ("128", .air, .red, "2026-12-02T10:04:00Z"),
        ("122", .air, .red, "2026-12-02T10:04:00Z"), ("127", .air, .red, "2026-12-02T10:10:00Z"),
        ("126", .air, .red, "2026-12-02T10:10:00Z"), ("124", .air, .red, "2026-12-02T10:10:00Z"),
        ("1293", .air, .red, "2026-12-02T10:10:00Z"), ("115", .air, .yellow, "2026-12-02T10:14:00Z"),
        ("109", .air, .yellow, "2026-12-02T10:15:00Z"),
      ]
      return Snapshot(alerts: Set(alerts.map { region, kind, level, since in
        Alert(region: region, kind: kind, level: level, since: try! Date(since, strategy: .iso8601))
      }))
    }()
  }

  extension AirAlertsFeature.State {
    /// The tab, the widgets and the settings at 10:27 UTC that morning, with Poltava's hromada chosen.
    static func preview(_ reading: Freshness.Reading, hromada: RegionID? = "1060") -> Self {
      var state = Self()
      state.regions = try? RegionTree.bundled()
      state.map = try? UkraineMap.bundled()
      state.now = try! Date("2026-12-02T10:27:00Z", strategy: .iso8601)
      state.reading = reading
      state.snapshot = reading == .noData ? nil : .preview
      state.answeredAt = state.now.addingTimeInterval(reading == .live ? -4 : -75)
      state.$settings.withLock { $0.hromada = hromada }
      return state
    }
  }

  extension StoreOf<AirAlertsFeature> {
    static func preview(_ reading: Freshness.Reading, hromada: RegionID? = "1060") -> StoreOf<AirAlertsFeature> {
      Store(initialState: .preview(reading, hromada: hromada)) { AirAlertsFeature() }
    }
  }

  #Preview("Tab, Live") {
    AirAlertsView(store: .preview(.live)).frame(width: 624, height: 440)
  }

  #Preview("Tab, Delayed") {
    AirAlertsView(store: .preview(.delayed)).frame(width: 624, height: 440)
  }

  #Preview("Tab, No data") {
    AirAlertsView(store: .preview(.noData)).frame(width: 624, height: 440)
  }

  #Preview("Tab, no hromada") {
    AirAlertsView(store: .preview(.live, hromada: nil)).frame(width: 624, height: 440)
  }

  #Preview("Hromada, Small") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.live))[0], size: .small)
  }

  #Preview("Hromada, Medium") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.live))[0], size: .medium)
  }

  #Preview("Hromada, Small, Delayed") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.delayed))[0], size: .small)
  }

  #Preview("Hromada, Medium, No data") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.noData))[0], size: .medium)
  }

  #Preview("Map, Medium") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.live))[1], size: .medium)
  }

  #Preview("Map, Wide") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.live))[1], size: .wide)
  }

  #Preview("Map, Full") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.live))[1], size: .full)
  }

  #Preview("Map, Full, Delayed") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.delayed))[1], size: .full)
  }

  #Preview("Map, Wide, No data") {
    HomeWidgetPreview(AirAlertsModule.homeWidgets(.preview(.noData))[1], size: .wide)
  }

  #Preview("Settings") {
    AirAlertsSettingsView(store: .preview(.live)).frame(width: 480).padding()
  }

  #Preview("Picker") {
    HromadaPicker(store: .preview(.live)) {}
  }
#endif
