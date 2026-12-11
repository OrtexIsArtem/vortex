import ComposableArchitecture
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureKeepAwake

@MainActor
struct KeepAwakeModuleTests {
  /// A utility that keeps nothing and needs no permission of macOS's lists; not recommended, as its lid-closed mode asks
  /// for an administrator password: only the user adds it.
  @Test
  func itIsAUtilityThatKeepsNothing() {
    let d = KeepAwakeModule.descriptor
    #expect(d.id == "keepawake" && d.symbol == "cup.and.saucer")
    #expect(d.kind == .utility && !d.hasTab)
    #expect(!d.isRecommended && !d.isBuiltIn && !d.isBeta && !d.hasOnboardingStep)
    #expect(d.keeps == nil && d.dataFolder == nil && d.eraseNote == nil)
    #expect(d.permissionNeeds.isEmpty && d.internetAccess == nil)
    #expect(!d.author.isEmpty)
    #expect(KeepAwakeModule.makeHomeWidgets().isEmpty)
  }

  /// Its one action is the cup, which shows its own mode: the window stays as it is, and there is no shortcut, which
  /// would change the mode unseen.
  @Test
  func itsOneActionIsTheCupWithTheWindowAsItIsAndNoShortcut() {
    let actions = KeepAwakeModule.makeUtilityActions()
    #expect(actions.map(\.id) == ["keepawake.mode"])
    #expect(UtilityAction.problems(actions, feature: KeepAwakeModule.id).isEmpty)
    #expect(actions[0].window == .unchanged && actions[0].permission == nil && actions[0].shortcut == nil)
    #expect(actions[0].symbol == KeepAwakeModule.symbol)
  }

  /// The countdown is its cover over the window; its settings hold the administrator permission.
  @Test
  func itHasACoverAndSettings() {
    #expect(KeepAwakeModule.makeWindowCover() != nil)
    #expect(KeepAwakeModule.makeSettings() != nil)
  }
}
