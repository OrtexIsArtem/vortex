import ComposableArchitecture
import Foundation
import VortexCore

/// Somebody else's programs that features work with (`CompanionModule`): whether this Mac has them, and what the notch says
/// once they are connected. `syncRunning` connects them as they start.
extension ShellFeature {
  /// Whether this Mac has the programs that `features` work with. Only their files and apps are looked for: that asks
  /// for no permission and runs nothing.
  func lookForCompanions(_ features: [FeatureDescriptor]) -> Effect<Action> {
    let companions = features.compactMap { feature in feature.companion.map { (id: feature.id, companion: $0) } }
    guard !companions.isEmpty else { return .none }
    return .run { send in
      var found: [FeatureID: OnboardingFeature.FoundCompanion] = [:]
      for (id, companion) in companions { found[id] = await look(for: companion) }
      await send(.companionsFound(found))
    }
  }

  private func look(for companion: Companion) async -> OnboardingFeature.FoundCompanion? {
    for program in companion.programs {
      if await files.info(program)?.isExecutable == true { return .program }
    }
    return await apps.isInstalled(companion.app) ? .app : nil
  }

  /// The onboarding is over: a line at the notch says which program was connected on the way, as no page did. Nothing
  /// passes while one of its features isn't: their page has said what is wrong.
  func tellWhatIsConnected(_ state: State) {
    let companions = state.runningFeatures.filter { $0.companion != nil }
    let connected = companions.first { feature in
      companions.allSatisfy { $0.companion?.app != feature.companion?.app || state.onboarding.stepsDone.contains($0.id) }
    }
    guard let program = connected?.companion else { return }
    @Shared(.notchCards) var cards
    let line = NotchLine(
      id: "connected", title: String(localized: "\(program.name) is connected", bundle: .module),
      text: program.note.map { String(localized: $0) }, staysFor: .seconds(6)
    )
    $cards.withLock { $0["onboarding"] = NotchCards(lines: [line]) }
  }
}
