import ComposableArchitecture
import SwiftUI
import VortexCore

/// Entry point the app shell reads. Registered in Features/Registry once it brings its catalog media.
@MainActor
public enum AirAlertsModule: FeatureModule {
  public static let id: FeatureID = AirAlertsFeature.id
  public static let title = LocalizedStringResource("Air Alerts", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "megaphone"
  public static let summary = LocalizedStringResource("Air-raid alerts across Ukraine and in your hromada", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("A map of Ukraine by alert level, and the status of your hromada.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"

  /// One store for the life of the app: the tab and the widgets show the same alerts.
  static let store = Store(initialState: AirAlertsFeature.State()) {
    AirAlertsFeature()
  }

  public static func makeTab() -> AnyView {
    AnyView(AirAlertsView(store: store))
  }

  public static func makeSettings() -> AnyView? {
    AnyView(AirAlertsSettingsView(store: store))
  }

  public static func makeHomeWidgets() -> [HomeWidget] {
    homeWidgets(store)
  }

  public static func setEnabled(_ isEnabled: Bool) {
    if isEnabled { store.send(.start) }
  }

  /// The hromada's status first, Small or Medium, then the map, Medium, Wide or Full.
  static func homeWidgets(_ store: StoreOf<AirAlertsFeature>) -> [HomeWidget] {
    [
      HomeWidget(
        id: "airalerts.status",
        feature: id,
        title: LocalizedStringResource("Your hromada", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.small, .medium]),
        view: HromadaWidget(store: store)
      ),
      HomeWidget(
        id: "airalerts.map",
        feature: id,
        title: LocalizedStringResource("Map", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.medium, .wide, .full]),
        view: MapWidget(store: store)
      ),
    ]
  }
}
