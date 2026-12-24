import SwiftUI
import VortexCore

/// The answers in a row, or one under another where they don't fit one; or the line to write one in.
struct CardAnswers: View {
  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void
  /// Of the white button: the one who waits stands on its middle.
  @Binding var mainWidth: CGFloat
  @Environment(\.cardStage) private var stage

  private var card: NotchCard { page.card }

  var body: some View {
    let order = CardButtons(card)
    if page.hasLine {
      HStack(alignment: .bottom, spacing: 8) {
        // Words that didn't get through: the way to their chat stands beside them.
        if !page.isWriting, !page.isOver, let open = order.open ?? order.main { button(open, isMain: false) }
        CardField(page: page, send: send)
      }
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          if let open = order.open { button(open, isMain: false) }
          Spacer(minLength: 0)
          if let write = order.write { button(write, isMain: false) }
          ForEach(order.others) { button($0, isMain: false) }
          if let main = order.main { button(main, isMain: true) }
        }
        VStack(spacing: 0) {
          ForEach([order.main].compactMap { $0 } + order.others) { button($0, isMain: $0 == order.main, isWide: true) }
          HStack(spacing: 8) {
            if let open = order.open { button(open, isMain: false) }
            Spacer(minLength: 0)
            if let write = order.write { button(write, isMain: false) }
          }
        }
      }
    }
  }

  /// The one just pressed lights up. The main one is off until it is ready, and beside a warning it isn't white.
  private func button(_ button: NotchCard.Button, isMain: Bool, isWide: Bool = false) -> some View {
    let isTaken = stage.answer(to: page.id) == button.id
    let isWhite = isMain && card.box?.warning == nil, isUnready = button.kind == .main && !page.isReady
    let look: CardButtonStyle.Look = switch button.kind {
    case _ where isWhite: .white
    case .open: .text
    case .write: .lastText
    default: isTaken ? .white : .quiet
    }
    let title = Text(verbatim: button.title), draft = Text("Draft…", bundle: .module)
    return Button {
      send(.buttonPressed(page.id, button: button.id))
    } label: {
      ZStack(alignment: look == .lastText ? .trailing : .center) {
        // As wide with a draft as without: a row that just fits mustn't become a stack as he leaves some words.
        if button.kind == .write { (page.hasWords ? title : draft).hidden() }
        button.kind == .write && page.hasWords ? draft : title
      }
      // One too long for a row of its own goes on in the next line: what a click says stands there whole.
      .lineLimit(button.title.unicodeScalars.count > NotchCard.longestAnswer ? 1 : nil)
      .multilineTextAlignment(.center)
      .padding(.vertical, Self.capsuleInset)
      .frame(minWidth: isMain ? Self.mainWords : nil, maxWidth: isWide ? .infinity : nil)
    }
    .buttonStyle(CardButtonStyle(look: look, isTaken: isTaken))
    .modifier(WakingAnswer(isWhite: isWhite, isUnready: isUnready))
    .disabled(isUnready)
    .modifier(AmongAnswers(request: page.id, id: button.id))
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { [stage] width in
      guard isMain else { return }
      // The one who waits leaps over to the middle of another button once the last one has gone.
      withAnimation(CardMotion.across(after: stage.wait)) { mainWidth = width }
    }
  }

  /// From a target's edge to its capsule.
  static let capsuleInset: CGFloat = 4
  /// The least room for the words of the main button: with its sides it is 56 pt wide, and both paws of the one who waits
  /// stand on its straight edge.
  private static let mainWords: CGFloat = 28
}

/// The order a card's buttons stand in. Without an answer on the card the white one is `write`; with none that is the main
/// one it is `open`, but for a card with rows.
struct CardButtons {
  let main: NotchCard.Button?
  /// Left of the main one.
  let others: [NotchCard.Button]
  /// Bare words: the way to the question at the left, own words at the answers.
  let open: NotchCard.Button?
  let write: NotchCard.Button?

  init(_ card: NotchCard) {
    func first(_ kind: NotchCard.Button.Kind) -> NotchCard.Button? { card.buttons.first { $0.kind == kind } }
    others = card.buttons.filter { $0.kind == .other }
    let main = first(.main) ?? (card.rows.isEmpty ? (others.isEmpty ? first(.write) : nil) ?? first(.open) : nil)
    self.main = main
    open = main?.kind == .open ? nil : first(.open)
    write = main?.kind == .write ? nil : first(.write)
  }
}

/// A capsule of the design system, or a bare word, in a target of at least 44 by 44 pt.
private struct CardButtonStyle: ButtonStyle {
  enum Look {
    case white, quiet, text, lastText
  }

  let look: Look
  let isTaken: Bool

  func makeBody(configuration: Configuration) -> some View {
    Group {
      switch look {
      case .white: PrimaryCapsuleButtonStyle(height: 36, fontSize: 13).makeBody(configuration: configuration)
      case .quiet: QuietCapsuleButtonStyle(height: 36, fontSize: 13).makeBody(configuration: configuration)
      case .text, .lastText:
        configuration.label
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(isTaken ? VortexColor.primaryText : VortexColor.secondaryText)
          .opacity(configuration.isPressed ? 0.7 : 1)
      }
    }
    .modifier(Press(isPressed: configuration.isPressed))
    .padding(.vertical, CardAnswers.capsuleInset)
    .frame(
      minWidth: VortexMetrics.hitTarget, minHeight: VortexMetrics.hitTarget,
      // A bare word, however short, begins where the texts above it do, or ends there.
      alignment: look == .text ? .leading : look == .lastText ? .trailing : .center
    )
    .contentShape(Rectangle())
  }

  /// It gives way under the pointer and springs back.
  private struct Press: ViewModifier {
    let isPressed: Bool
    @Environment(\.reduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
      content
        .animation(.spring(response: 0.2, dampingFraction: 0.6)) { $0.scaleEffect(isPressed && !reduceMotion ? 0.95 : 1) }
    }
  }
}

/// The white answer reaches its full white as a click on it begins to count: the card is deaf until then. Each wakes by
/// itself, as one that comes with another request finds its row already there. One that isn't ready sleeps on.
private struct WakingAnswer: ViewModifier {
  let isWhite: Bool
  var isUnready = false
  @State private var isAwake = false
  @Environment(\.cardStage) private var stage
  @Environment(\.isCardRowIn) private var isIn

  func body(content: Content) -> some View {
    content
      .animation(CardMotion.wake(after: stage.wait)) { $0.opacity(isUnready || isWhite && !isAwake ? 0.45 : 1) }
      .onChange(of: isIn, initial: true) { isAwake = isIn }
  }
}
