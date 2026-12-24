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
  /// Until then its main answer is off: all that it asks was in sight and, of several answers, one is ticked.
  var isReady = true
  /// The rows ticked on a card that takes several.
  var ticks: Set<String> = []
  /// The person writes an answer in place of the buttons.
  var isWriting = false
  var draft = ""
  var isDraftCopied = false
  /// Its feature waits for words of the person's own.
  var takesWords = false

  var hasWords: Bool { !draft.allSatisfy(\.isWhitespace) }
  /// A line stands where the answers stood: the person writes in it, or what he has written can't be sent any more.
  var hasLine: Bool { isWriting || hasWords && !takesWords }
}

/// What one panel at the notch draws.
enum CardContent: Equatable {
  case card(CardPage)
  case line(NotchCardsFeature.News)

  /// What is out now.
  init?(_ state: NotchCardsFeature.State) {
    if let id = state.open?.inSight, let request = state.requests[id: id], let position = state.position {
      self = .card(
        CardPage(
          id: id, card: request.card, index: position.index, count: position.count, isOver: state.isOver, isReady: request.isReady,
          ticks: request.ticks, isWriting: state.isWriting, draft: request.draft, isDraftCopied: request.isDraftCopied,
          takesWords: request.takesWords
        )
      )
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

  /// The same, once all that it asks was in sight.
  var read: CardContent {
    guard case var .card(page) = self else { return self }
    page.isReady = true
    return .card(page)
  }

  var isCard: Bool { if case .card = self { true } else { false } }
  var isWriting: Bool { if case let .card(page) = self { page.isWriting } else { false } }

  /// Its first words, for VoiceOver.
  var title: String {
    switch self {
    case let .card(page): page.card.title
    case let .line(news): news.line.title
    }
  }
}

/// Each as wide as its place says: what is out keeps its width as something else takes its place.
struct CardContentView: View {
  let content: CardContent
  let place: CardPlace
  let send: (NotchCardsFeature.Action) -> Void

  var body: some View {
    switch content {
    case let .card(page):
      HeightOffer(height: { min($0, place.maxHeight(of: page.card) - place.notchHeight) }) {
        NotchCardView(page: page, send: send)
          .frame(width: place.cardWidth)
      }
      .transition(CardRows())
    case let .line(news):
      NotchLineView(line: news.line) { send(.linePressed(news.id)) }
        .frame(width: place.lineWidth)
        .transition(CardRows())
    }
  }
}

/// What one panel at the notch shows, and where it is on its way.
@MainActor
@Observable
final class CardPanelModel {
  private(set) var content: CardContent
  private(set) var stage: CardStage
  /// Where the pointer is, from the content's top left corner below the notch; nil off the panel.
  private(set) var pointer: CGPoint?
  /// It hardly goes up or down.
  @ObservationIgnored private var isPointerSlow = false
  @ObservationIgnored private var pointerMovedAt: TimeInterval = 0
  /// Grows as two fingers turn the card: the trackpad ticks.
  var ticks = 0
  private(set) var place: CardPlace

  init(content: CardContent, place: CardPlace, isOut: Bool = false) {
    self.content = content
    self.place = place
    let size = content.size(at: place)
    stage = CardStage(size: size, bud: place.bud(for: size), hasEars: place.hasEars, isOut: isOut)
    hold(under: [])
  }

  /// The answer to the request in sight has just been given.
  var isAnswered: Bool { stage.taken.map { content.id == AnyHashable($0.request) } ?? false }

  func comeOut() {
    stage.isOut = true
  }

  /// Back into the notch, with the ears it has by now.
  func goBack(earWidth: CGFloat) {
    forgetOldAnswer()
    place = place.with(earWidth: earWidth)
    stage.bud = place.bud(for: stage.size)
    stage.hasEars = place.hasEars
    stage.isOut = false
    // The one who waits goes with it if it holds the edge.
    stage.closing = stage.closing == .pulls ? .folds : nil
  }

  func show(_ content: CardContent, size: CGSize) {
    forgetOldAnswer()
    if case let (.card(page), .card(last)) = (content, self.content), page.id != last.id {
      stage.side = page.index < last.index ? -1 : 1
    } else {
      stage.side = 0
    }
    self.content = content
    stage.size = size
    stage.bud = place.bud(for: size)
  }

  /// The one who waits begins to close the card, pulls at it, or is stopped.
  func close(_ closing: CardStage.Closing?) {
    stage.closing = closing
  }

  /// Where the limits have their bars.
  func hold(under bars: [CGRect]) {
    stage.grip = CardMotion.grip(under: bars, width: stage.size.width)
  }

  /// All that it asks was in sight: the main answer wakes, and what is on its way goes on.
  func read() {
    content = content.read
  }

  /// The person has pressed a button of the request in sight, and the rules took it.
  func take(_ button: String, of request: NotchCardsFeature.Request.ID) {
    stage.taken = .init(request: request, button: button)
  }

  private func forgetOldAnswer() {
    if !isAnswered { stage.taken = nil }
  }

  /// `point` is in the panel, `width` wide, from its top left corner; `time` in seconds.
  func movePointer(to point: CGPoint?, in width: CGFloat, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
    let shoulder = (width - stage.size.width) / 2, last = pointer
    pointer = point.map { CGPoint(x: $0.x - shoulder, y: $0.y - place.notchHeight) }
    // In points a second. How long it rested before says nothing of its way.
    isPointerSlow = if let last, let pointer { abs(pointer.y - last.y) < 100 * min(time - pointerMovedAt, 0.05) } else { false }
    pointerMovedAt = time
  }

  /// Whether the pointer slows down on this row, and isn't only on its way over it, which begins slowly too.
  func means(_ row: CGRect) -> Bool {
    isPointerSlow && pointer.map(row.insetBy(dx: 0, dy: 8).contains) ?? false
  }
}

/// A card or a line, black in both themes: it is a part of the notch.
struct CardPanelView: View {
  let model: CardPanelModel
  let send: (NotchCardsFeature.Action) -> Void
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    let stage = model.stage
    let outline = CardOutline(stage, hangs: model.place.notch != nil, reduceMotion: reduceMotion)
    let goesHome = model.isAnswered && !stage.isOut && !reduceMotion
    ZStack(alignment: .top) {
      CardBlack(outline: outline)
        .frame(width: stage.size.width, height: stage.size.height)
        .overlay(alignment: .top) {
          CardContentView(content: model.content, place: model.place, send: send)
            // The notch's height at the top stays free of anything to press.
            .padding(.top, model.place.notchHeight)
            // The answer just given goes into the notch in proportion to the black.
            .animation(CardMotion.home) {
              $0.scaleEffect(
                goesHome ? stage.bud.height / stage.size.height : 1,
                anchor: UnitPoint(x: stage.bud.midX / stage.size.width, y: 0)
              )
            }
            .frame(maxWidth: .infinity)
            .frame(height: CardMetrics.maxHeight, alignment: .top)
        }
        .overlay(alignment: .bottomLeading) {
          if !reduceMotion, model.content.isCard || stage.closing != nil { CardCloser(stage: stage) }
        }
        // The line he writes in stays the same one as it grows, with the caret where he is.
        .id(reduceMotion && !model.content.isWriting ? stage.size.height : 0)
        .transition(CardExchange())
    }
    // Its place doesn't hang on the panel's height, which follows the card's.
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .pulled(stage.closing)
    .onPreferenceChange(LimitBars.self) { model.hold(under: $0) }
    .environment(\.cardStage, stage)
    .environment(model)
    .sensoryFeedback(.alignment, trigger: model.ticks)
    .animation(CardMotion.fade(isOut: stage.isOut, isAnswered: model.isAnswered)) {
      $0.opacity(stage.isOut || model.place.notch != nil && !reduceMotion ? 1 : 0)
    }
    .environment(\.colorScheme, .dark)
  }
}

/// All of the notch's black, or with a hairline around it where it doesn't hang from the notch.
struct CardBlack: View {
  let outline: CardOutline
  @Environment(\.cardPull) private var pull

  var body: some View {
    var outline = outline
    outline.pull = pull
    var inside = outline
    inside.inset = outline.hangs ? 0 : 1
    return ZStack {
      if !outline.hangs { outline.fill(VortexColor.line) }
      inside.fill(VortexColor.notch)
    }
  }
}

// MARK: - Sizes

enum CardMetrics {
  static let width: CGFloat = 440
  static let lineWidth: CGFloat = 400
  /// What the notch has over this, a card and a line have more.
  static let notchWidth: CGFloat = 200
  /// A card's; one with a question has more, as that stands there whole with all it can be answered with.
  static let height: CGFloat = 380
  static let maxHeight: CGFloat = 560
  static let padding: CGFloat = 16
}

extension CardPlace {
  /// The notch's height included. Every display with a notch has room for the highest.
  fileprivate func maxHeight(of card: NotchCard) -> CGFloat {
    let height = card.box == nil && !card.isCalledFor ? CardMetrics.maxHeight : CardMetrics.height
    guard case let .menuBar(_, visible) = self else { return height }
    return min(height, visible.height - ScreenGeometry.menuBarGap - ScreenGeometry.menuBarMargin)
  }
}

/// Offers its one view another height than it got itself, and is as large as that view then is.
struct HeightOffer: Layout {
  /// Of what it got; without a limit that is infinite.
  let height: @Sendable (CGFloat) -> CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    subviews[0].sizeThatFits(offer(proposal))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews[0].place(at: bounds.origin, proposal: offer(proposal))
  }

  private func offer(_ proposal: ProposedViewSize) -> ProposedViewSize {
    ProposedViewSize(width: proposal.width, height: height(proposal.height ?? .infinity))
  }
}

extension CardContent {
  /// Its size at `place`, the notch's height included: as high as its text, up to a limit.
  @MainActor
  func size(at place: CardPlace) -> CGSize {
    let view = CardContentView(content: self, place: place) { _ in }.padding(.top, place.notchHeight)
    let limit = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CardMetrics.maxHeight)
    let size = NSHostingController(rootView: view).sizeThatFits(in: limit)
    return CGSize(width: size.width, height: min(size.height.rounded(.up), limit.height))
  }
}
