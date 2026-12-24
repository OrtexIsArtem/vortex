import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Entry point the app shell reads; registered in Features/Registry.
@MainActor
public enum TasksModule: FeatureModule {
  public static let id: FeatureID = TasksFeature.id
  public static let title = LocalizedStringResource("Tasks", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "checklist"
  public static let summary = LocalizedStringResource("Frame a bug on screen, keep its text and where it came from", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("Press a shortcut, frame a bug on screen and press Return. Vortex keeps the screenshot, the text it reads in it and the app it came from.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
  public static let isRecommended = true
  public static let keeps: LocalizedStringResource? = LocalizedStringResource("Tasks with their screenshots and text.", bundle: .atURL(Bundle.module.bundleURL))
  public static let dataFolder: String? = "Tasks"
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )
  public static let permissionNeeds = [
    PermissionNeed(
      .screenRecording,
      reason: LocalizedStringResource("Turns a screenshot into a new task.", bundle: .atURL(Bundle.module.bundleURL))
    ),
  ]

  /// One store for the life of the app: the shortcut works while the window is closed.
  static let store = Store(initialState: TasksFeature.State()) {
    TasksFeature()
  }

  private static var overlay: CaptureOverlay?
  private static var screenOverlay: TaskScreenOverlay?

  public static func makeTab() -> AnyView {
    AnyView(TasksView(store: store))
  }

  public static func makeSettings() -> AnyView? {
    AnyView(TasksSettingsView(store: store))
  }

  /// Erase Data: forgets the "New task" shortcut, kept in the shared defaults rather than the data folder. The shell
  /// erases the tables, the settings file and the screenshots' folder itself.
  public static func eraseData() async {
    @Dependency(\.hotkeyClient) var hotkeys
    await hotkeys.reset(.captureTask)
  }

  public static func setEnabled(_ isEnabled: Bool) {
    if overlay == nil {
      overlay = CaptureOverlay(store: store)
      screenOverlay = TaskScreenOverlay(store: store)
      #if DEBUG
        if QA.isActive { registerQACommands() }
      #endif
    }
    store.send(isEnabled ? .start : .stop)
  }

  #if DEBUG
    /// QA mode: `tasks press=plus` clicks «+» (or the "New task" shortcut: `entry kind=hotkey id=captureTask`), and
    /// `press=turnOn|restart` presses the Screen Recording row in the settings.
    private static func registerQACommands() {
      QA.register(command: "tasks") { arguments in
        if arguments["press"] == "plus" {
          guard QA.isShowing(.tab(id)) else { throw QAError("«+» is on the Tasks tab, in the open window") }
          store.send(.captureRequested)
          return
        }
        let pressed = try QAPermissions.pressRow(
          arguments,
          needs: permissionNeeds,
          statuses: store.permissionStatuses,
          turnOn: { store.send(.turnOnTapped($0)) },
          restart: { store.send(.restartTapped) }
        )
        guard pressed else { throw QAError("tasks takes press=plus, press=turnOn or press=restart") }
      }
    }
  #endif
}
