import SwiftUI
import VortexCore

/// A request on the card at the notch: who asks and about what, the question, its answers and the limits. Every press
/// names the request it was drawn for.
struct NotchCardView: View {
  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void
  @Environment(\.cardStage) private var stage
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
            limits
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
          answers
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
        .offset(y: Self.capsuleInset)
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

  /// The answers in a row, or one under another where they don't fit one; or the line to write one in.
  @ViewBuilder private var answers: some View {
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

  /// The upper edge of the white capsule on the card, below the notch.
  private var mainTop: CGFloat {
    Self.headerHeight + questionHeight + (card.rows.isEmpty ? 0 : rowsHeight) + Self.answersTop + Self.capsuleInset
  }

  /// `5 hours ━━━━── 72%  Week ━━━━━━ 91%`, and the note beside them, or below where it doesn't fit. Those with a note of
  /// their own stand one under another.
  private var limits: some View {
    ViewThatFits(in: .horizontal) {
      if card.meters.allSatisfy({ $0.note == nil }) {
        HStack(spacing: 6) {
          meters
          note
            .padding(.leading, Self.betweenMeters)
            .layoutPriority(1)
        }
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 6) { meters }
          note
        }
        .padding(.vertical, 9)
      } else {
        VStack(alignment: .leading, spacing: 4) {
          meterRows
          note
        }
        .padding(.vertical, 9)
      }
    }
    .font(.system(size: 11))
    .foregroundStyle(VortexColor.secondaryText)
    .lineLimit(1)
  }

  /// All in one row, so the bars share equally what the words leave.
  private var meters: some View {
    ForEach(card.meters) { meter in
      title(of: meter)
        .padding(.leading, meter == card.meters.first ? 0 : Self.betweenMeters)
        .layoutPriority(1)
      if let value = meter.value { MeterBar(value: value) }
      percentage(of: meter)
        .layoutPriority(2)
    }
  }

  /// `5 hours ━━━━── 72%   Resets at 16:27`, a row each, in columns. The bars have what the words leave.
  private var meterRows: some View {
    Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 4) {
      ForEach(card.meters) { meter in
        GridRow {
          title(of: meter)
            .layoutPriority(1)
          MeterBar(value: meter.value ?? 0)
            .opacity(meter.value == nil ? 0 : 1)
          percentage(of: meter)
            .layoutPriority(1)
            .gridColumnAlignment(.trailing)
          Text(verbatim: meter.note ?? "")
            .padding(.leading, Self.betweenMeters)
            .layoutPriority(1)
            .gridColumnAlignment(.trailing)
        }
      }
    }
  }

  private func title(of meter: NotchCard.Meter) -> some View {
    Text(verbatim: meter.title)
      .accessibilityValue(meter.percent ?? Text(verbatim: ""))
  }

  private func percentage(of meter: NotchCard.Meter) -> some View {
    (meter.percent ?? Text(verbatim: "–"))
      .monospacedDigit()
      .accessibilityHidden(true)
  }

  @ViewBuilder private var note: some View {
    if let note = card.metersNote { Text(verbatim: note) }
  }

  // MARK: Gaps

  /// Hide's target, right below the notch.
  private static let headerHeight: CGFloat = 40
  /// How far the header's text stands below the middle of its row, for the room above it to equal the sides'.
  private static let headerDrop: CGFloat = 8
  /// From the header's row to the question's first line.
  private static let questionTop: CGFloat = 3
  /// From the question to the answers' targets, and from a target's edge to its capsule.
  private static let answersTop: CGFloat = 8
  fileprivate static let capsuleInset: CGFloat = 4
  /// The least room for the words of the main button: with its sides it is 56 pt wide, and both paws of the one who waits
  /// stand on its straight edge.
  private static let mainWords: CGFloat = 28
  /// More than within a meter.
  private static let betweenMeters: CGFloat = 10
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

extension NotchCard.Meter {
  fileprivate var percent: Text? {
    value.map { Text($0, format: .percent.precision(.fractionLength(0))) }
  }
}

extension VerticalAlignment {
  private enum Answers: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
  }

  /// The upper edge of the answers' targets, below the rows.
  fileprivate static let answers = VerticalAlignment(Answers.self)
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
    .padding(.vertical, NotchCardView.capsuleInset)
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

/// The one who waits stands on the white button, under the arrows, where nothing else is, and stays there as the card
/// turns. It comes last, looks where the pointer is, and is glad of an answer, whichever it is. It takes no room.
private struct CardBuddy: View {
  let page: CardPage
  let isNeeded: Bool
  let mainWidth: CGFloat
  /// The upper edge of the white button, from the top of the card below the notch.
  let edge: CGFloat
  @Environment(CardPanelModel.self) private var panel: CardPanelModel?
  @Environment(\.cardStage) private var stage
  @Environment(\.isCardRowIn) private var isRowIn
  @Environment(\.reduceMotion) private var reduceMotion

  /// So far from the card's side it never touches the question.
  private static let farthest: CGFloat = 77

  var body: some View {
    let isIn = stage.isOut && isRowIn && isNeeded, isGlad = stage.taken != nil
    let isWorried = page.card.isProblem || page.card.box?.warning != nil
    let ground: [AnyHashable] = [page.id, page.isWriting]
    NotchBuddyView(
      cue: .init(
        mood: isWorried ? .worried : .waiting, isGlad: isGlad, isOut: isIn && stage.closing == nil, closing: stage.closing,
        ground: ground, wait: stage.wait
      ),
      isOnCard: true, home: home, gaze: gaze
    )
    .frame(width: 0, height: 0, alignment: .bottom)
    .offset(x: -fromSide)
    // On its way to the side it goes up and down with its row all the same.
    .geometryGroup()
    // It moves with its button as that comes. It goes with the words, but home with an answer, unless a line comes there.
    .animation(CardMotion.rowIn(2)) { $0.offset(y: isIn || isGlad || reduceMotion ? 0 : -CardMotion.rowTravel) }
    .animation(fade(isIn: isIn, isGlad: isGlad)) { $0.opacity(isIn || isGlad && !stage.isOut && !reduceMotion ? 1 : 0) }
  }

  /// It comes in its own way; with Reduce Motion it fades, after its button and with the answer.
  private func fade(isIn: Bool, isGlad: Bool) -> Animation? {
    if isIn { return reduceMotion ? CardMotion.rowIn(3, after: stage.wait) : nil }
    return isGlad ? CardMotion.answerOut(after: stage.wait) : CardMotion.rowOut
  }

  /// Its middle over the middle of the button.
  private var fromSide: CGFloat { min(CardMetrics.padding + mainWidth / 2, Self.farthest).rounded() }

  /// The middle of the notch, or of what the card grew out of; its eyes stand higher than its paws.
  private var home: CGSize {
    CGSize(width: stage.bud.midX - stage.size.width + fromSide, height: 8 - edge)
  }

  /// The pointer; or, while the person writes, about where the next letter goes: it reads along.
  private var gaze: CGVector {
    let next = CGPoint(x: 60 + CGFloat(page.draft.count % 45) * 7, y: edge + 18)
    guard let point = page.isWriting ? next : panel?.pointer else { return .zero }
    return CGVector(from: CGPoint(x: stage.size.width - fromSide, y: edge - 7), to: point)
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

private struct MeterBar: View {
  let value: Double
  /// It runs up to its value as its row comes.
  @Environment(\.isCardRowIn) private var isIn
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    Capsule()
      .fill(VortexColor.notchTrack)
      .overlay {
        Rectangle()
          .fill(VortexColor.notchText)
          .animation(CardMotion.meter) {
            $0.scaleEffect(x: isIn || reduceMotion ? min(max(value, 0), 1) : 0, anchor: .leading)
          }
      }
      .clipShape(Capsule())
      .frame(minWidth: 24, idealWidth: 24, maxWidth: .infinity)
      .frame(height: 3)
      .background {
        GeometryReader { Color.clear.preference(key: LimitBars.self, value: [$0.frame(in: CardList.space)]) }
      }
      .accessibilityHidden(true)
  }
}
