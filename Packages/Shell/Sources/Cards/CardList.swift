import SwiftUI
import VortexCore

/// The rows of a card, one under another, and what it says under them. What doesn't fit scrolls, and ends within a row: so
/// it shows that there is more. In a list that the person calls for each is one line; an answer stands there whole, and
/// below them all a sample of one.
struct CardList: View {
  /// Where the pointer is on the card, as `CardPanelModel` knows it.
  static let space = NamedCoordinateSpace.named("card")

  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void
  /// The row the pointer has last meant.
  @State private var pointed: String?

  var body: some View {
    VStack(spacing: 0) {
      ViewThatFits(in: .vertical) {
        list
        EndWithinARow(isOff: page.isWriting) {
          CardScroll { list }
          // Only to be measured.
          ForEach(page.card.rows) { self.row($0).hidden() }
        }
      }
      .layoutPriority(1)
      if let shown {
        CardSample(lines: shown.sample, height: min(page.card.rows.map(\.sample.count).max() ?? 0, 10))
          .modifier(AmongAnswers(request: page.id))
          .padding(.horizontal, CardMetrics.padding)
          .padding(.top, 6)
          // The eyes of the one who waits on a white button stay below it.
          .padding(.bottom, page.card.buttons.contains { $0.kind == .main } ? 4 : 0)
      }
    }
  }

  /// The row whose sample stands in the frame; none on a card without samples.
  private var shown: NotchCard.Row? {
    let rows = page.card.rows
    return rows.contains { !$0.sample.isEmpty } ? rows.first { $0.id == pointed } ?? rows.first : nil
  }

  private var list: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(page.card.rows) { row in
        self.row(row)
          .overlay(alignment: .top) {
            if row.id != page.card.rows.first?.id {
              Hairline()
                .padding(.horizontal, CardMetrics.padding)
                .modifier(AmongAnswers(request: page.id))
            }
          }
      }
      if let text = page.card.text {
        Text(verbatim: text)
          .font(.system(size: 12))
          .foregroundStyle(VortexColor.secondaryText)
          .lineLimit(1)
          .padding(.horizontal, CardMetrics.padding)
          .padding(.top, 2)
          .padding(.bottom, 6)
          .modifier(AmongAnswers(request: page.id))
      }
    }
  }

  private func row(_ row: NotchCard.Row) -> some View {
    CardListRow(
      row: row, request: page.id, isWhole: !page.card.isCalledFor, isTicked: page.card.takesSeveral ? page.ticks.contains(row.id) : nil,
      isShown: row.id == shown?.id, press: { send(.buttonPressed(page.id, button: row.id)) },
      point: shown == nil ? nil : { pointed = row.id }
    )
  }
}

/// What an answer would look like, drawn in letters: in a frame with room for so many lines, or fewer where the card has none.
/// What is larger scrolls both ways, and fades where there is more.
private struct CardSample: View {
  let lines: [String]
  let height: Int
  @State private var isLonger = false
  @State private var isWider = false

  var body: some View {
    // Three lines at least.
    HeightOffer(height: { max($0, 56) }) {
      Text(verbatim: String(repeating: "\n", count: height - 1))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .hidden()
    }
    .overlay {
      ScrollView([.horizontal, .vertical]) {
        Text(verbatim: lines.joined(separator: "\n"))
          .fixedSize()
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .onGeometryChange(for: [Bool].self) { sample in
            let shown = sample.bounds(of: .scrollView) ?? .infinite
            return [shown.maxY < sample.size.height - 1, shown.maxX < sample.size.width - 1]
          } action: { more in
            (isLonger, isWider) = (more[0], more[1])
          }
      }
      .defaultScrollAnchor(.topLeading)
      .scrollIndicators(.never)
      .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
      .mask { fade(isLonger, .top, .bottom, in: VStackLayout(spacing: 0)) }
      .mask { fade(isWider, .leading, .trailing, in: HStackLayout(spacing: 0)) }
      .id(lines)
    }
    .font(.system(size: 11.5, design: .monospaced))
    .foregroundStyle(VortexColor.secondaryText)
    .background(VortexColor.raised, in: .rect(cornerRadius: 8, style: .continuous))
  }

  private func fade(_ isOn: Bool, _ start: UnitPoint, _ end: UnitPoint, in stack: some Layout) -> some View {
    AnyLayout(stack) {
      Rectangle()
      LinearGradient(colors: [.black, isOn ? .clear : .black], startPoint: start, endPoint: end)
        .frame(width: end == .trailing ? 20 : nil, height: end == .bottom ? 20 : nil)
    }
  }
}

/// An empty rounded square, white with a check once it is on.
private struct Tick: View {
  let isOn: Bool

  var body: some View {
    RoundedRectangle(cornerRadius: 5, style: .continuous)
      .fill(isOn ? VortexColor.accent : .clear)
      .strokeBorder(isOn ? .clear : VortexColor.tertiaryText, lineWidth: 1.5)
      .frame(width: 16, height: 16)
      .overlay {
        if isOn {
          Image(systemName: "checkmark")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(VortexColor.onAccent)
        }
      }
  }
}

/// Leaves its first view, which scrolls, the room there is, but for what would end it between the words of two rows: they
/// fade there. The rows are its other views.
private struct EndWithinARow: Layout {
  /// The line below grows by one of its own: a row less at once would let it hop.
  let isOff: Bool

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard !isOff else { return subviews[0].sizeThatFits(proposal) }
    let room = proposal.height ?? .infinity
    var (top, end) = (CGFloat.zero, CGFloat.zero)
    for row in subviews.dropFirst() {
      let height = row.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height
      if top + 32 <= room { end = min(room, top + height - 12) }
      top += height
    }
    return subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: end))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}

/// `Fix the login tests  server      waits 3 min`: the title is cut first, the rest never. What an answer means stands
/// under it.
private struct CardListRow: View {
  let row: NotchCard.Row
  let request: NotchCardsFeature.Request.ID
  let isWhole: Bool
  /// Nil: the card takes one answer, which needs no tick.
  let isTicked: Bool?
  /// Its sample stands in the frame.
  let isShown: Bool
  let press: () -> Void
  /// The pointer means it, and isn't only on its way to another row or to the frame below them. Nil: nobody asks.
  let point: (() -> Void)?
  @Environment(CardPanelModel.self) private var panel: CardPanelModel?
  @Environment(\.cardStage) private var stage

  var body: some View {
    Group {
      if row.isButton {
        Button(action: press) { label.background { fill } }
          .buttonStyle(.plain)
          .accessibilityAddTraits(isTicked == true ? .isSelected : [])
      } else {
        label.accessibilityElement(children: .combine)
      }
    }
    .modifier(AmongAnswers(request: request, id: row.id))
  }

  private var label: some View {
    HStack(alignment: .top, spacing: 10) {
      if let isTicked { Tick(isOn: isTicked) }
      VStack(alignment: .leading, spacing: 1) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(verbatim: row.title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(VortexColor.primaryText)
          if let text = row.text {
            Text(verbatim: text)
              .layoutPriority(1)
          }
          Spacer(minLength: 0)
          if let note = row.note {
            Text(verbatim: note)
              .monospacedDigit()
              .layoutPriority(2)
          }
        }
        if let detail = row.detail { Text(verbatim: detail) }
      }
    }
    .font(.system(size: 12))
    .foregroundStyle(VortexColor.secondaryText)
    .lineLimit(isWhole ? nil : 1)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, CardMetrics.padding)
    .padding(.vertical, 6)
    .frame(minHeight: VortexMetrics.hitTarget)
    .contentShape(Rectangle())
  }

  /// Quiet under the pointer and as long as the frame shows its sample, and brighter once the row is the answer. The panel
  /// tells where the pointer is: it never has the keyboard.
  private var fill: some View {
    GeometryReader { row in
      let isTaken = stage.answer(to: request) == self.row.id
      let place = row.frame(in: CardList.space)
      let isUnderPointer = panel?.pointer.map(place.contains) ?? false
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(isTaken ? VortexColor.track : VortexColor.raised)
        .opacity(isTaken || isUnderPointer || isShown ? 1 : 0)
        .padding(.horizontal, CardMetrics.padding / 2)
        // Off the lines between the rows.
        .padding(.vertical, 2)
        .task(id: point != nil && isUnderPointer ? panel?.pointer : nil) {
          guard let point, isUnderPointer else { return }
          // On its way to another row or to the frame it doesn't rest.
          if panel?.means(place) != true, (try? await Task.sleep(for: .milliseconds(100))) == nil { return }
          point()
        }
    }
  }
}
