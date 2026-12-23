import ComposableArchitecture
import SwiftUI

/// A feature's own onboarding page, shown after the permission pages. The shell asks for it with
/// `FeatureModule.makeOnboardingStep()` and hosts the view; the onboarding offers Skip until the feature marks the step
/// done in `@Shared(.onboardingStepsDone)`.
public struct OnboardingStep {
  public var id: FeatureID
  public var title: LocalizedStringResource
  public var view: AnyView
  /// For a feature with a `companion`: connects it, as the button on `view` does, and returns once that is over, with a
  /// line that says why it couldn't. The shell calls it by itself as the feature is added, in the onboarding or in the
  /// catalog, right after it has started. In the onboarding only what couldn't be connected has a page, one for all
  /// features of that companion in place of their views.
  public var connect: (@MainActor () async -> String?)?

  @MainActor
  public init(
    id: FeatureID, title: LocalizedStringResource, view: some View, connect: (@MainActor () async -> String?)? = nil
  ) {
    self.id = id
    self.title = title
    self.view = AnyView(view)
    self.connect = connect
  }
}

extension SharedReaderKey where Self == InMemoryKey<Set<FeatureID>>.Default {
  /// Feature steps that are done: a feature inserts its own id, and the onboarding then shows Next instead of Skip.
  public static var onboardingStepsDone: Self {
    Self[.inMemory("onboardingStepsDone"), default: []]
  }
}
