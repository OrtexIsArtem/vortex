import ComposableArchitecture
import GRDB
import Testing
import VortexCore

@testable import FeatureAirAlerts

@MainActor
struct AirAlertsFeatureTests {
  @Test
  func incrementButtonTapped() async {
    let store = TestStore(initialState: AirAlertsFeature.State()) {
      AirAlertsFeature()
    }

    await store.send(.incrementButtonTapped) {
      $0.count = 1
    }
  }

  /// The template's widget follows Home's rules: at most two widgets, each with one to three sizes, ids that start with
  /// the feature's id. A feature of yours keeps this test for its own widgets.
  @Test
  func templateWidgetsFollowTheRules() {
    let widgets = AirAlertsModule.makeHomeWidgets()
    #expect(!widgets.isEmpty)
    #expect(HomeWidget.problems(widgets, feature: AirAlertsModule.id).isEmpty)
  }

  /// Once the feature keeps tables, prove they and their migrations carry its id, as Erase Data finds them by it:
  /// put the feature's own migrator here in place of this example.
  @Test
  func tablesAndMigrationsCarryTheFeatureId() async throws {
    var migrator = DatabaseMigrator()
    migrator.registerMigration("airalerts.v1") { db in
      try db.create(table: "airalerts_item") { $0.autoIncrementedPrimaryKey("id") }
    }
    let names = try await migrator.names()
    #expect(names.tables.allSatisfy { $0.hasPrefix("airalerts_") }, "\(names.tables)")
    #expect(names.migrations.allSatisfy { $0.hasPrefix("airalerts.") }, "\(names.migrations)")
  }
}
