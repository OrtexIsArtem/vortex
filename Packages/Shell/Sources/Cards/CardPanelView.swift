import Observation
import SwiftUI
import VortexCore
import VortexPlatform

/// The request in sight, as its card draws it.
struct CardPage: Equatable {
  let id: NotchCardsFeature.Request.ID
  var card: NotchCard
  /// Its place on the card, from 1, and how many requests there are.
  var index = 1
  var count = 1
  /// It needs no answer any more: its buttons are off.
  var isOver = false
}

/// What one panel at the notch draws.
enum CardContent: Equatable {
  case card(CardPage)
  case line(NotchCardsFeature.News)

  /// What is out now.
  init?(_ state: NotchCardsFeature.State) {
    if let id = state.open?.inSight, let card = state.inSight, let position = state.position {
      self = .card(CardPage(id: id, card: card, index: position.index, count: position.count, isOver: state.isOver))
    } else if let id = state.openLine?.id, let news = state.news[id: id] {
      self = .line(news)
    } else {
      return nil
    }
  }

  /// What would come out next.
  init?(nextIn state: NotchCardsFeature.State) {
    if let request = state.requests.first(where: { $0.phase == .waiting }) {
      self = .card(CardPage(id: request.id, card: request.card))
    } else if let news = state.nextNews {
      self = .line(news)
    } else {
      return nil
    }
  }

  var id: AnyHashable {
    switch self {
    case let .card(page): page.id
    case let .line(news): news.id
    }
  }

  /// Its first words, for VoiceOver.
  var title: String {
    switch self {
    case let .card(page): page.card.title
    case let .line(news): news.line.title
    }
  }
}

struct CardContentView: View {
  let content: CardContent
  let send: (NotchCardsFeature.Action) -> Void

  var body: some View {
    switch content {
    case let .card(page): NotchCardView(page: page, send: send)
    case let .line(news): NotchLineView(line: news.line) { send(.linePressed(news.id)) }
    }
  }
}

/// What one panel at the notch shows, and how far its outline has grown.
@MainActor
@Observable
final class CardPanelModel {
  var content: CardContent
  /// The content's size, without the shoulders of the outline, which follows it.
  var size: CGSize
  /// Where the closed notch cuts into it, see `WindowPresentationModel.notch`.
  let notch: CGRect?
  var isExpanded = false
  /// Where the request in sight came from: 1 the right, −1 the left.
  var side: CGFloat = 1

  init(content: CardContent, size: CGSize, notch: CGRect?) {
    self.content = content
    self.size = size
    self.notch = notch
  }
}

/// A card or a line in the outline that grows out of the notch, or drops under the menu bar icon as the window does.
/// Black in both themes: it is a part of the notch.
struct CardPanelView: View {
  let model: CardPanelModel
  let send: (NotchCardsFeature.Action) -> Void
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    let size = model.size
    let shoulder = model.notch == nil ? 0 : VortexMetrics.shoulder

    ZStack(alignment: .top) {
      CardContentView(content: model.content, send: send)
        // The notch's height at the top stays free of anything to press.
        .padding(.top, model.notch?.height ?? 0)
        .frame(width: size.width, height: size.height, alignment: .top)
        // Rewritten, its texts take their new place at once and only the outline moves; they would show through each other.
        .animation(nil, value: model.content)
        // Slides as one: without this the buttons would stand in their place from the start.
        .geometryGroup()
        .id(model.content.id)
        .transition(Slide(model: model, isReduced: reduceMotion))
    }
    .fadesInWindow(model.isExpanded, reduceMotion: reduceMotion)
    .frame(width: size.width + shoulder * 2, height: size.height, alignment: .top)
    .background(VortexColor.notch)
    .windowOutline(notch: model.notch, isExpanded: model.isExpanded, reduceMotion: reduceMotion)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .environment(\.colorScheme, .dark)
  }
}

/// The next request comes in from its side as the last one leaves at the other. With Reduce Motion they fade.
private struct Slide: Transition {
  /// Read as it moves: the one that leaves goes the way the next one comes.
  let model: CardPanelModel
  let isReduced: Bool

  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .offset(x: isReduced ? 0 : -phase.value * model.side * model.size.width)
      .opacity(isReduced && !phase.isIdentity ? 0 : 1)
  }
}

// MARK: - Sizes

enum CardMetrics {
  static let width: CGFloat = 440
  /// How much wider than the notch a card is at least.
  static let besideNotch: CGFloat = 240
  static let maxHeight: CGFloat = 380
  static let lineWidth: CGFloat = 360
  static let padding: CGFloat = 16
}

extension CardContent {
  /// Its size at `place`, the notch's height included: a card is as wide as the place says, a line as its words need
  /// within what the place allows; both are as high as their text, a card up to its limit.
  @MainActor
  func size(at place: CardPlace) -> CGSize {
    let view = CardContentView(content: self) { _ in }.padding(.top, place.notchHeight)
    switch self {
    case .card:
      let limit = CGSize(width: place.cardWidth, height: CardMetrics.maxHeight)
      let height = NSHostingController(rootView: view.frame(width: limit.width)).sizeThatFits(in: limit).height
      return CGSize(width: limit.width, height: min(height.rounded(.up), limit.height))
    case .line:
      let ideal = NSHostingView(rootView: view.fixedSize()).fittingSize
      let widths = place.lineWidths
      return CGSize(
        width: min(max(ideal.width.rounded(.up), widths.lowerBound), widths.upperBound), height: ideal.height.rounded(.up)
      )
    }
  }
}
