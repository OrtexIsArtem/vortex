import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Entry point the app shell reads; registered in Features/Registry.
@MainActor
public enum AirAlertsModule: FeatureModule {
  public static let id: FeatureID = AirAlertsFeature.id
  public static let title = LocalizedStringResource("Air Alerts", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "megaphone"
  public static let summary = LocalizedStringResource("Air-raid alerts across Ukraine and in your hromada", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource(
    "A map of Ukraine by alert level, and the status of your hromada, from the official Ukraine Alarm data. It isn't an official warning system: follow the sirens and the official Air Alert app.",
    bundle: .atURL(Bundle.module.bundleURL)
  )
  public static let author = "@OrtexIsArtem"
  public static let isBeta = true
  public static let regionLabel: LocalizedStringResource? = LocalizedStringResource("For Ukraine", bundle: .atURL(Bundle.module.bundleURL))
  public static let keeps: LocalizedStringResource? = LocalizedStringResource(
    "Your hromada, the switches, the latest list of regions, and your alerts.in.ua token if you added one.",
    bundle: .atURL(Bundle.module.bundleURL)
  )
  public static let eraseNote: LocalizedStringResource? = LocalizedStringResource(
    "Your alerts.in.ua token leaves the keychain.",
    bundle: .atURL(Bundle.module.bundleURL)
  )
  public static let dataFolder: String? = "AirAlerts"
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )
  public static let permissionNeeds = [
    PermissionNeed(
      .notifications,
      reason: LocalizedStringResource("Tells you when an alert over your hromada starts and ends, if you turn that on.", bundle: .atURL(Bundle.module.bundleURL)),
      isOptional: true
    ),
  ]
  public static let internetAccess: InternetAccess? = AirAlertsFeature.internetAccess(withFallback: AirAlertsFeature.offersFallback)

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

  /// The token is the one thing kept outside the feature's settings file and folder.
  public static func eraseData() async {
    @Dependency(\.keychainClient) var keychain
    await keychain.delete(AirAlertsFeature.tokenService, AirAlertsFeature.tokenAccount)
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
