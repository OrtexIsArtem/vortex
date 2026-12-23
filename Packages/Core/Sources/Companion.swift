import Foundation

/// Somebody else's program that a feature works with, as it declares it (`FeatureModule.companion`): plain data the
/// shell reads. Features that name the same `app` are one family to the person: one page of the onboarding connects them
/// all (`OnboardingStep.connect`), and its Features page shows them together under `label`.
public struct Companion: Equatable, Sendable {
  /// The bundle id of its app.
  public var app: String
  /// What is connected, by its own name: "Claude Code".
  public var name: String
  /// Where its command may lie. Whoever has it uses the program for what the feature is about, so on a first run the
  /// feature is checked; the app alone doesn't say so. Empty for a feature that is never checked for it.
  public var programs: [URL]
  /// A short label from the feature's own bundle: "For Claude".
  public var label: LocalizedStringResource

  public init(app: String, name: String, programs: [URL] = [], label: LocalizedStringResource) {
    self.app = app
    self.name = name
    self.programs = programs
    self.label = label
  }
}
