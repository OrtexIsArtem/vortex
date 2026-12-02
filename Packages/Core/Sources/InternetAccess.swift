import Foundation

/// What a feature that goes online reaches, and why: plain data the shell shows before the feature is added, and turns
/// into all that `InternetClient` lets it reach while it runs. A feature without it never goes online.
public struct InternetAccess: Equatable, Sendable {
  /// A host the feature reaches, with a note when it does so only sometimes.
  public struct Host: Equatable, Sendable {
    /// Exact and in lowercase, without a scheme, port or path: "siren.pp.ua". Reached only by https on port 443.
    public var name: String
    /// When the feature reaches it, if not always, from the feature's own bundle: "only if you add your alerts.in.ua
    /// token".
    public var note: LocalizedStringResource?

    public init(name: String, note: LocalizedStringResource? = nil) {
      self.name = name
      self.note = note
    }
  }

  public var hosts: [Host]
  /// What the feature does there and how often, from its own bundle: "Checks for alerts every 10 seconds."
  public var reason: LocalizedStringResource

  public init(hosts: [Host], reason: LocalizedStringResource) {
    self.hosts = hosts
    self.reason = reason
  }
}
