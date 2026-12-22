import FeatureAgents
import FeatureAirAlerts
import FeatureClipboard
import FeatureHome
import FeatureKeepAwake
import FeatureKeyboardCleaning
import FeatureOutages
import FeatureScreenText
import FeatureSecrets
import FeatureShelf
import FeatureTasks
import FeatureTimer
import VortexCore

/// Every feature the app ships with, in default sidebar order.
///
/// One import and one line per feature. Removing a feature: delete its folder, its import and line here, its widgets
/// in HomeLayouts.swift and its name in `features` in Packages/Package.swift.
@MainActor
public enum FeatureRegistry {
  public static let all: [any FeatureModule.Type] = [
    HomeModule.self,
    TimerModule.self,
    TasksModule.self,
    ClipboardModule.self,
    ShelfModule.self,
    AgentsModule.self,
    SecretsModule.self,
    AirAlertsModule.self,
    OutagesModule.self,
    KeyboardCleaningModule.self,
    ScreenTextModule.self,
    KeepAwakeModule.self,
  ]

  public static func module(for id: FeatureID) -> (any FeatureModule.Type)? {
    all.first { $0.id == id }
  }
}
