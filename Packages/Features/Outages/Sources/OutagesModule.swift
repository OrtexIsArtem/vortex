import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Entry point the app shell reads; registered in Features/Registry.
@MainActor
public enum OutagesModule: FeatureModule {
  public static let id: FeatureID = OutagesFeature.id
  public static let title = LocalizedStringResource("Power Outages", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "bolt"
  public static let summary = LocalizedStringResource("Power outage schedules in Ukraine, for your queue", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("Today's and tomorrow's schedule for your region and queue, half-hour by half-hour, with the time to the next change. From the operators' own pages and open mirrors of them; the notch and a notification can warn you 10 minutes before an outage.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
  public static let isBeta = true
  public static let country: Country? = Country(
    code: "UA", timeZones: ["Europe/Kyiv", "Europe/Simferopol", "Europe/Kiev", "Europe/Uzhgorod", "Europe/Zaporozhye"],
    label: LocalizedStringResource("For Ukraine", bundle: .atURL(Bundle.module.bundleURL))
  )
  public static let keeps: LocalizedStringResource? = LocalizedStringResource("Your region and queue, and the last schedule each source gave.", bundle: .atURL(Bundle.module.bundleURL))
  public static let dataFolder: String? = "Outages"
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )
  public static let permissionNeeds = [
    PermissionNeed(
      .notifications,
      reason: LocalizedStringResource("Tells you 10 minutes before the power goes off.", bundle: .atURL(Bundle.module.bundleURL)),
      isOptional: true
    ),
  ]
  /// The hosts of every region's sources (`Region.all`); a Mac asks only those of the region chosen.
  public static let internetAccess: InternetAccess? = InternetAccess(
    hosts: [
      InternetAccess.Host(name: "app.yasno.ua", note: note("only for Kyiv and Dnipropetrovsk Oblast")),
      InternetAccess.Host(name: "raw.githubusercontent.com", note: note("the open mirrors of the schedules, for most regions")),
      InternetAccess.Host(name: "www.poe.pl.ua", note: note("only for Poltava Oblast")),
      InternetAccess.Host(name: "be-svitlo.oe.if.ua", note: note("only for Ivano-Frankivsk Oblast")),
      InternetAccess.Host(name: "www.ztoe.com.ua", note: note("only for Zhytomyr Oblast")),
      InternetAccess.Host(name: "www.roe.vsei.ua", note: note("only for Rivne Oblast")),
      InternetAccess.Host(name: "oblenergo.cv.ua", note: note("only for Chernivtsi Oblast")),
      InternetAccess.Host(name: "off.energy.mk.ua", note: note("only for Mykolaiv Oblast")),
    ],
    reason: LocalizedStringResource("Checks your region's schedule every 15 minutes.", bundle: .atURL(Bundle.module.bundleURL))
  )

  /// One store for the life of the app: the schedule and the notch go on while the window is closed.
  static let store = Store(initialState: OutagesFeature.State()) {
    OutagesFeature()
  } withDependencies: {
    #if DEBUG
      // QA mode reads its fixtures on the day they were recorded: `outages now=` sets the feature's clock.
      if QA.isActive { $0.date = DateGenerator { qaNow.value ?? Date() } }
    #endif
  }

  public static func makeTab() -> AnyView {
    AnyView(OutagesView(store: store))
  }

  public static func makeSettings() -> AnyView? {
    AnyView(OutagesSettingsView(store: store))
  }

  /// "Now" and "Spiral". Neither has a control of its own, so a click on either opens the tab.
  public static func makeHomeWidgets() -> [HomeWidget] {
    // The samples' own store: the sample's state, and a reducer that does nothing.
    let sample: StoreOf<OutagesFeature> = Store(initialState: .sample) { EmptyReducer() }
    return [
      HomeWidget(
        id: "outages.now",
        feature: id,
        title: LocalizedStringResource("Now", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.small, .medium, .wide]),
        opensTab: true,
        view: OutagesHomeWidget(store: store),
        sample: OutagesHomeWidget(store: sample)
      ),
      HomeWidget(
        id: "outages.spiral",
        feature: id,
        title: LocalizedStringResource("Spiral", bundle: .atURL(Bundle.module.bundleURL)),
        place: .grid([.medium]),
        opensTab: true,
        view: OutagesSpiralWidget(store: store),
        sample: OutagesSpiralWidget(store: sample)
      ),
    ]
  }

  public static func setEnabled(_ isEnabled: Bool) {
    #if DEBUG
      registerQACommands()
    #endif
    store.send(isEnabled ? .start : .stop)
  }

  private static func note(_ key: String.LocalizationValue) -> LocalizedStringResource {
    LocalizedStringResource(key, bundle: .atURL(Bundle.module.bundleURL))
  }
}
