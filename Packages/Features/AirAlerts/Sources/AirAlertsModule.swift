import ComposableArchitecture
import SwiftUI
import VortexCore

/// Entry point the app shell reads; registered in Features/Registry.
@MainActor
public enum AirAlertsModule: FeatureModule {
  public static let id: FeatureID = AirAlertsFeature.id
  public static let title = LocalizedStringResource("Air Alerts", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "megaphone"
  public static let summary = LocalizedStringResource("Air-raid alerts across Ukraine and in your area", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource(
    "A map of Ukraine by alert level, and the status of your area, from the official Ukraine Alarm data. It isn't an official warning system: follow the sirens and the official Air Alert app.",
    bundle: .atURL(Bundle.module.bundleURL)
  )
  public static let author = "@OrtexIsArtem"
  public static let isBeta = true
  public static let country: Country? = Country(
    code: "UA", timeZones: ["Europe/Kyiv", "Europe/Simferopol", "Europe/Kiev", "Europe/Uzhgorod", "Europe/Zaporozhye"],
    label: LocalizedStringResource("For Ukraine", bundle: .atURL(Bundle.module.bundleURL))
  )
  public static let keeps: LocalizedStringResource? = LocalizedStringResource("Your area, the switches and the latest list of regions.", bundle: .atURL(Bundle.module.bundleURL))
  public static let dataFolder: String? = "AirAlerts"
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )
  public static let permissionNeeds = [
    PermissionNeed(
      .notifications,
      reason: LocalizedStringResource("Tells you when an alert over your area starts and ends, if you turn that on.", bundle: .atURL(Bundle.module.bundleURL)),
      isOptional: true
    ),
  ]
  public static let internetAccess: InternetAccess? = InternetAccess(
    hosts: [InternetAccess.Host(name: "siren.pp.ua")],
    reason: LocalizedStringResource("Checks for alerts every 10 seconds, and the list of regions once a week.", bundle: .atURL(Bundle.module.bundleURL))
  )

  /// One store for the life of the app: the tab, the widgets and the notch show the same alerts.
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
    #if DEBUG
      registerQACommands()
    #endif
    store.send(isEnabled ? .start : .stop)
  }

  /// The place's status first, Small or Medium, then the map, Medium, Wide or Full. Neither has a control of its own, so
  /// a click on either opens the tab.
  static func homeWidgets(_ store: StoreOf<AirAlertsFeature>) -> [HomeWidget] {
    [
      HomeWidget(
        id: "airalerts.status",
        feature: id,
        title: LocalizedStringResource("Your area", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.small, .medium]),
        opensTab: true,
        view: AreaWidget(store: store),
        sample: AreaWidgetSample()
      ),
      HomeWidget(
        id: "airalerts.map",
        feature: id,
        title: LocalizedStringResource("Map", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.medium, .wide, .full]),
        opensTab: true,
        view: MapWidget(store: store),
        sample: MapWidgetSample(store: store)
      ),
    ]
  }
}
