import SwiftUI
import VortexCore

/// A request on the card at the notch: who asks and about what, the question, its answers and the limits. Every press
/// names the request it was drawn for.
struct NotchCardView: View {
  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void
  @Environment(\.reduceMotion) private var reduceMotion
  @State private var questionHeight = VortexMetrics.hitTarget
  @State private var rowsHeight: CGFloat = 0
  @State private var mainWidth: CGFloat = 80

  private var card: NotchCard { page.card }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      CardRow(turn: 0) { header }
      CardRow(turn: 1) {
        // What the question says comes before the box, which can scroll.
        HStack(alignment: .top, spacing: 0) {
          question
            .padding(.top, Self.questionTop)
            // Or the first of its rows reads as the last line of a long one.
            .padding(.bottom, card.rows.isEmpty || card.isCalledFor ? 0 : Self.answersTop)
            .cardWords([page.id.card, card.title, text ?? ""], turn: 0)
          // Its place is always kept, but on a card no other request joins: the text doesn't move as one does.
          if !card.isCalledFor {
            ZStack(alignment: .topTrailing) {
              Color.clear.frame(width: VortexMetrics.hitTarget * 2)
              if page.count > 1 { pager.cardWords("pager", turn: 0, slides: false) }
            }
            // A box stands right under the words, and the arrows reach over its corner.
            .frame(height: card.box == nil ? VortexMetrics.hitTarget : 0, alignment: .top)
          }
        }
        .layoutPriority(1)
        if let box = card.box {
          CardBoxView(box: box) { send(.boxRead(page.id, box)) }
            .padding(.horizontal, CardMetrics.padding)
            .padding(.top, 11)
            // The eyes of the one who waits stay below it.
            .padding(.bottom, 4)
            .cardWords([page.id.card] + box.words, turn: 1)
        }
      }
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { questionHeight = $0 }
      VStack(spacing: 0) { answersRow }
        // With rows, with a box or with neither the answers stand too far apart to move over.
        .id([card.rows.isEmpty, card.box == nil])
        .transition(CardRows())
      CardRow(turn: 3) {
        if !card.meters.isEmpty {
          VStack(spacing: 0) {
            PulledHairline()
            CardMeters(card: card)
              .padding(.horizontal, CardMetrics.padding)
              .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
          }
          .cardWords("limits", turn: 2, slides: false, hangs: true)
        }
      }
    }
    .foregroundStyle(VortexColor.primaryText)
    .coordinateSpace(CardList.space)
  }

  private var answersRow: some View {
    let hasMain = CardButtons(card).main != nil
    // Nobody stands on a card without a white button, nor on words that can't be sent any more.
    let isNeeded = hasMain && !page.isOver && (page.takesWords || !page.hasLine)
    return CardRow(turn: 2, hasAnswers: true) {
      VStack(spacing: 0) {
        // Together they have no gaps, so four options fit above the limits.
        if !card.rows.isEmpty {
          CardList(page: page, send: send)
            .padding(.vertical, card.buttons.isEmpty ? 4 : 0)
            .disabled(page.isOver)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
        }
        if card.rows.isEmpty || !card.buttons.isEmpty {
          CardAnswers(page: page, send: send, mainWidth: $mainWidth)
            .cardWords([page.isWriting, page.hasLine], turn: 1, slides: false)
            .alignmentGuide(.answers) { $0[.top] }
            .padding(.horizontal, CardMetrics.padding)
            .padding(.top, card.rows.isEmpty || hasMain ? Self.answersTop : 0)
            .padding(.bottom, card.rows.isEmpty || hasMain || page.hasLine ? Self.answersTop : 0)
        }
      }
      // What he has written stays for him to copy.
      .modifier(SwitchedOff(isOn: page.isOver && !page.hasLine))
      // The capsules stand 4 pt inside their targets: 16 pt from the card's edge, as at the sides, or 12 from the limits.
      .padding(.bottom, card.meters.isEmpty ? 4 : 0)
      // Another question or other answers come anew, as they are deaf at first (`NotchCard.asked`).
      .cardWords([page.id.card] + card.asked, turn: 1)
    }
    .overlay(alignment: Alignment(horizontal: .trailing, vertical: .answers)) {
      // On the line it stands left of the arrow.
      CardBuddy(page: page, isNeeded: isNeeded, mainWidth: page.isWriting ? 100 : mainWidth, edge: mainTop)
        .offset(y: CardAnswers.capsuleInset)
    }
  }

  /// Under the question; on a card with rows it stands under those. A line keeps its place when nobody needs it any more, so
  /// it is said here.
  private var text: String? {
    if page.isOver, page.hasLine { return String(localized: "No answer needed any more", bundle: .module) }
    return card.rows.isEmpty ? card.text : nil
  }

  // MARK: The rows

  /// `Claude · Fix the login tests · vortex`, the middle one cut first, and Hide.
  private var header: some View {
    HStack(spacing: 0) {
      HStack(spacing: 0) {
        Text(verbatim: card.sender)
          .layoutPriority(2)
        if let topic = card.topic {
          Text(verbatim: " · \(topic)")
        }
        if let place = card.place {
          Text(verbatim: " · \(place)")
            .layoutPriority(1)
        }
      }
      .accessibilityElement(children: .combine)
      .padding(.top, Self.headerDrop)
      .cardWords([card.sender, card.topic, card.place], turn: 0)
      Spacer(minLength: 0)
      Button {
        send(.hidePressed(page.id))
      } label: {
        Text("Hide", bundle: .module)
          // Never touches a long header.
          .padding(.leading, 12)
          .padding(.trailing, CardMetrics.padding)
          .padding(.top, Self.headerDrop)
          .frame(minWidth: 64, minHeight: Self.headerHeight, alignment: .trailing)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .fixedSize()
    }
    .font(.system(size: 12))
    .foregroundStyle(VortexColor.secondaryText)
    .lineLimit(1)
    .padding(.leading, CardMetrics.padding)
  }

  private var question: some View {
    VStack(alignment: .leading, spacing: 4) {
      title
        .layoutPriority(1)
      if let text {
        Text(verbatim: text)
          .font(.system(size: 13))
          .foregroundStyle(VortexColor.secondaryText)
          // Above a box it is a part of what is asked: never cut.
          .lineLimit(card.box == nil ? 3 : nil)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.leading, CardMetrics.padding)
  }

  /// Where a click answers it, it is never cut, and stands there smaller if it takes more than three lines. Where nothing
  /// does, it ends after three.
  @ViewBuilder private var title: some View {
    let title = Text(verbatim: card.title), large = title.font(.system(size: 15, weight: .semibold))
    if card.rows.isEmpty && card.buttons.allSatisfy({ $0.kind == .open }) || card.title.unicodeScalars.count > NotchCard.longestTitle {
      large.lineLimit(3)
    } else {
      // Room for three of its lines, not for four.
      HeightOffer(height: { _ in 60 }) {
        ViewThatFits(in: .vertical) {
          large
          title.font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  /// `‹ 1 of 2 ›` beside the question's first line. Its left half goes back and its right half on, each 44 pt to click at
  /// least, right below Hide; at an end the arrow is dim.
  private var pager: some View {
    HStack(spacing: 7) {
      arrow("chevron.left", isOn: hasPrevious)
      Text("\(page.index) of \(page.count)", bundle: .module)
        .monospacedDigit()
        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(page.index)))
        .foregroundStyle(VortexColor.secondaryText)
      arrow("chevron.right", isOn: hasNext)
    }
    .font(.system(size: 12, weight: .medium))
    .lineLimit(1)
    .padding(.top, Self.questionTop + 1)
    .padding(.trailing, CardMetrics.padding)
    .frame(minWidth: VortexMetrics.hitTarget * 2, minHeight: VortexMetrics.hitTarget, alignment: .topTrailing)
    .fixedSize()
    .overlay {
      HStack(spacing: 0) {
        half(Text("Previous request", bundle: .module), .previousPressed, isOn: hasPrevious)
        half(Text("Next request", bundle: .module), .nextPressed, isOn: hasNext)
      }
    }
  }

  private var hasPrevious: Bool { page.index > 1 }
  private var hasNext: Bool { page.index < page.count }

  private func arrow(_ symbol: String, isOn: Bool) -> some View {
    Image(systemName: symbol)
      .foregroundStyle(isOn ? VortexColor.primaryText : VortexColor.track)
      .accessibilityHidden(true)
  }

  private func half(_ label: Text, _ action: NotchCardsFeature.Action, isOn: Bool) -> some View {
    Button {
      send(action)
    } label: {
      Color.clear.contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!isOn)
    .accessibilityLabel(label)
  }

  /// The upper edge of the white capsule on the card, below the notch.
  private var mainTop: CGFloat {
    Self.headerHeight + questionHeight + (card.rows.isEmpty ? 0 : rowsHeight) + Self.answersTop + CardAnswers.capsuleInset
  }

  // MARK: Gaps

  /// Hide's target, right below the notch.
  private static let headerHeight: CGFloat = 40
  /// How far the header's text stands below the middle of its row, for the room above it to equal the sides'.
  private static let headerDrop: CGFloat = 8
  /// From the header's row to the question's first line.
  private static let questionTop: CGFloat = 3
  /// From the question to the answers' targets.
  private static let answersTop: CGFloat = 8
}

/// A request that is over says so in place of its answers, so nothing moves under the pointer.
private struct SwitchedOff: ViewModifier {
  let isOn: Bool

  func body(content: Content) -> some View {
    content
      .animation(CardMotion.rowOut) { $0.opacity(isOn ? 0 : 1) }
      .disabled(isOn)
      .overlay {
        if isOn {
          Text("No answer needed any more", bundle: .module)
            .font(.system(size: 13))
            .foregroundStyle(VortexColor.secondaryText)
            .cardWords("over", turn: 0, slides: false)
        }
      }
  }
}

extension VerticalAlignment {
  private enum Answers: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
  }

  /// The upper edge of the answers' targets, below the rows.
  fileprivate static let answers = VerticalAlignment(Answers.self)
}
