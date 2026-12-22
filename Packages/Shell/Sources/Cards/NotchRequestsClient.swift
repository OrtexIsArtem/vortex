import Combine
import ComposableArchitecture
import VortexCore

/// What features ask and tell at the closed notch (`@Shared(.notchCards)`), as the shell hears of it.
struct NotchRequestsClient: Sendable {
  /// Every feature's entry now, then after every change, however fast they come: a request taken back and written again
  /// is a new one.
  var changes: @Sendable () async -> AsyncStream<[FeatureID: NotchCards]>
}

extension NotchRequestsClient: DependencyKey {
  static let liveValue = NotchRequestsClient(
    changes: {
      @SharedReader(.notchCards) var cards
      let (stream, continuation) = AsyncStream.makeStream(of: [FeatureID: NotchCards].self)
      let subscription = UncheckedSendable($cards.publisher.sink { continuation.yield($0) })
      continuation.onTermination = { _ in subscription.value.cancel() }
      return stream
    }
  )

  /// None in tests, which send `notchCardsChanged` themselves.
  static let testValue = NotchRequestsClient(changes: { .finished })
}

extension DependencyValues {
  var notchRequests: NotchRequestsClient {
    get { self[NotchRequestsClient.self] }
    set { self[NotchRequestsClient.self] = newValue }
  }
}
