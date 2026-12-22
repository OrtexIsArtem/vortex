import ComposableArchitecture

extension AgentsBridge: DependencyKey {
  /// Silent until the bridge is in.
  static let liveValue = AgentsBridge(
    events: { .never },
    answer: { _, _, _ in false },
    openChats: { nil }
  )

  static let testValue = AgentsBridge()
}

extension ClaudeConnection: DependencyKey {
  /// Silent until the bridge is in.
  static let liveValue = ClaudeConnection(
    connect: { .failed },
    disconnect: { false },
    isConnected: { nil },
    refresh: {}
  )

  static let testValue = ClaudeConnection()
}
