import Foundation

/// Somebody else's program that a feature works with, as it declares it (`FeatureModule.companion`): plain data the
/// shell reads. The onboarding's Features page says with `label` that this Mac has it, and on a first run checks the
/// feature where one of its `programs` is there.
public struct Companion: Equatable, Sendable {
  /// The bundle id of its app.
  public var app: String
  /// Where its command may lie. Whoever has it uses the program for what the feature is about; the app alone doesn't
  /// say so.
  public var programs: [URL]
  /// A short label from the feature's own bundle: "Claude is on this Mac".
  public var label: LocalizedStringResource

  public init(app: String, programs: [URL], label: LocalizedStringResource) {
    self.app = app
    self.programs = programs
    self.label = label
  }
}
