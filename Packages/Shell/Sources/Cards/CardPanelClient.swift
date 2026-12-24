import ComposableArchitecture

/// What NotchCardsFeature asks of the panel (`CardController`), which draws the feature's state and follows it by itself.
@DependencyClient
struct CardPanelClient: Sendable {
  /// The pointer is where the card would stand.
  var isPlaceTaken: @Sendable () async -> Bool = { false }
}

extension CardPanelClient: DependencyKey {
  static let liveValue = CardPanelClient(isPlaceTaken: { await CardController.shared.isPlaceTaken() })

  static let testValue = CardPanelClient()
}

extension DependencyValues {
  var cardPanel: CardPanelClient {
    get { self[CardPanelClient.self] }
    set { self[CardPanelClient.self] = newValue }
  }
}
