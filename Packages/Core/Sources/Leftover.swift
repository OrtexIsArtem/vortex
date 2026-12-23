import ComposableArchitecture

/// What a removed feature couldn't take back outside Vortex, and the command that does it by hand. The feature's page in
/// the catalog shows both, with a Copy button, as long as the feature isn't added.
public struct Leftover: Equatable, Sendable {
  /// What stays, and what to do with the command: a sentence of the feature's own.
  public var text: String
  public var command: String

  public init(text: String, command: String) {
    self.text = text
    self.command = command
  }
}

extension SharedReaderKey where Self == InMemoryKey<[FeatureID: Leftover]>.Default {
  /// Leftovers by feature, until Vortex quits: a feature writes only its own, and takes it back as it starts again.
  public static var leftovers: Self {
    Self[.inMemory("leftovers"), default: [:]]
  }
}
