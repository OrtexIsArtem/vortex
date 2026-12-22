import ComposableArchitecture

/// The panel that draws the open card at the notch, as NotchCardsFeature sees it. It draws the feature's state, so the
/// feature only says when it comes and goes.
@DependencyClient
struct CardPanelClient: Sendable {
  var events: @Sendable () async -> AsyncStream<CardPanelEvent> = { .finished }
  /// Brings out what the state shows, on the display with the pointer; again while it is out, places it anew. One the
  /// person called back takes a click at once.
  var present: @Sendable (_ isCalled: Bool) async -> Void
  var dismiss: @Sendable () async -> Void
  /// The pointer is where the card would stand.
  var isPlaceTaken: @Sendable () async -> Bool = { false }
}

enum CardPanelEvent: Equatable, Sendable {
  case pointerChanged(isInside: Bool)
}

extension CardPanelClient: DependencyKey {
  static let liveValue = CardPanelClient(
    events: { await CardController.shared.events() },
    present: { isCalled in await CardController.shared.present(isCalled: isCalled) },
    dismiss: { await CardController.shared.dismiss() },
    isPlaceTaken: { await CardController.shared.isPlaceTaken() }
  )

  static let testValue = CardPanelClient()
}

extension DependencyValues {
  var cardPanel: CardPanelClient {
    get { self[CardPanelClient.self] }
    set { self[CardPanelClient.self] = newValue }
  }
}
