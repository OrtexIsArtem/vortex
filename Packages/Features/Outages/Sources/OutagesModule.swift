import ComposableArchitecture
import SwiftUI
import VortexCore

/// Entry point the app shell reads. Register it in Features/Registry.
@MainActor
public enum OutagesModule: FeatureModule {
  public static let id: FeatureID = OutagesFeature.id
  public static let title = LocalizedStringResource("Power Outages", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "bolt"
  public static let summary = LocalizedStringResource("Power outage schedules for your queue", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("Today's and tomorrow's schedule for your region and queue.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"

  /// One store for the life of the app: the schedule is kept while the window is closed.
  static let store = Store(initialState: OutagesFeature.State()) {
    OutagesFeature()
  }

  public static func makeTab() -> AnyView {
    AnyView(OutagesView(store: store))
  }

  public static func makeSettings() -> AnyView? {
    AnyView(OutagesSettingsView(store: store))
  }

  public static func makeHomeWidgets() -> [HomeWidget] {
    [
      HomeWidget(
        id: "outages.now",
        feature: id,
        title: LocalizedStringResource("Now", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.small, .medium, .wide]),
        view: OutagesHomeWidget(store: store)
      ),
    ]
  }
}
