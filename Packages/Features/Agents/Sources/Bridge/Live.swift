import ComposableArchitecture
import Foundation
import VortexCore

extension LiveConnection {
  static let live = LiveConnection(folder: DataFolder.url.appending(path: "Agents"))
}

extension AgentsBridge: DependencyKey {
  static let liveValue = live(.live)
  static let testValue = AgentsBridge()

  /// Each reading of the events is a listening of its own, and only the newest one answers.
  static func live(_ connection: LiveConnection) -> AgentsBridge {
    let newest = LockIsolated(LiveBridge(connection))
    return AgentsBridge(
      events: {
        let bridge = LiveBridge(connection)
        newest.setValue(bridge)
        return bridge.listen()
      },
      answer: { await newest.value.answer($0, $1, $2) },
      decide: { await newest.value.decide($0, $1) },
      openChats: { await newest.value.openChats() }
    )
  }
}

extension ClaudeConnection: DependencyKey {
  static let liveValue = ClaudeConnection(
    connect: { await LiveConnection.live.connect() },
    disconnect: { await LiveConnection.live.disconnect() },
    isConnected: { await LiveConnection.live.isConnected() },
    refresh: { _ = await LiveConnection.live.refresh() }
  )

  static let testValue = ClaudeConnection()
}
