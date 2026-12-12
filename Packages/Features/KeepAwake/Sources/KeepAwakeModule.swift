import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Entry point the app shell reads; registered in Features/Registry. A utility: its whole look is the cup in Home's
/// utilities strip with its caption, the countdown over the window and its settings page.
@MainActor
public enum KeepAwakeModule: UtilityModule {
  public static let id: FeatureID = KeepAwakeFeature.id
  public static let title = LocalizedStringResource("Stay Awake", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "cup.and.saucer"
  public static let summary = LocalizedStringResource("Keep your Mac awake, even with the lid closed", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("One button in your utilities switches three modes: “Standard”, as macOS decides; “Stay awake”, while the lid is open; and “Stay awake, lid closed”, for agents and long jobs, which needs an administrator password once. On low battery, or when it runs hot, your Mac sleeps after a 10-second countdown you can cancel.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )

  /// One store for the life of the app: the mode outlives any view.
  static let store = Store(initialState: KeepAwakeFeature.State()) {
    KeepAwakeFeature()
  }

  /// The cup: each click switches to the next mode, which it shows itself, so the window stays as it is and the strip
  /// stays out. No shortcut: the mode would change unseen.
  public static func makeUtilityActions() -> [UtilityAction] {
    [
      UtilityAction(
        id: KeepAwakeFeature.actionID,
        feature: id,
        symbol: symbol,
        label: title,
        help: LocalizedStringResource("Switch how your Mac sleeps", bundle: .atURL(Bundle.module.bundleURL)),
        window: .unchanged
      ) {
        store.send(.buttonTapped)
      },
    ]
  }

  /// The countdown before the Mac sleeps, over the window while it runs.
  public static func makeWindowCover() -> AnyView? {
    AnyView(CountdownView(store: store))
  }

  /// The administrator permission, and «Remove permission».
  public static func makeSettings() -> AnyView? {
    AnyView(KeepAwakeSettingsView(store: store))
  }

  /// At launch and as it is added, the automatic undo turns off what Vortex left on, then the cup reads macOS; stopped,
  /// the automatic undo again, and Vortex's assertion goes. A SleepDisabled set outside Vortex stays either way.
  public static func setEnabled(_ isEnabled: Bool) {
    #if DEBUG
      // A QA run takes commands only on its own channel (VortexPlatform's `QA`): KeepAwakeQA.swift.
      registerQACommands()
    #endif
    store.send(isEnabled ? .started : .stopped)
  }
}
