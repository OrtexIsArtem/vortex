import SwiftUI
import VortexCore

/// The rows of a card, one under another, and what it says under them. What doesn't fit scrolls, and ends within a row: so
/// it shows that there is more. In a list that the person calls for each is one line; an answer stands there whole.
struct CardList: View {
  /// Where the pointer is on the card, as `CardPanelModel` knows it.
  static let space = NamedCoordinateSpace.named("card")

  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void

  var body: some View {
    ViewThatFits(in: .vertical) {
      list
      EndWithinARow(isOff: page.isWriting) {
        CardScroll { list }
        // Only to be measured.
        ForEach(page.card.rows) { self.row($0).hidden() }
      }
    }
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
      row: row, request: page.id, isWhole: !page.card.isCalledFor, isTicked: page.card.takesSeveral ? page.ticks.contains(row.id) : nil
    ) { send(.buttonPressed(page.id, button: row.id)) }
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
  let press: () -> Void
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

  /// Quiet under the pointer, and brighter once the row is the answer. The panel tells where the pointer is: it never has
  /// the keyboard.
  private var fill: some View {
    GeometryReader { row in
      let isTaken = stage.answer(to: request) == self.row.id
      let isUnderPointer = panel?.pointer.map { row.frame(in: CardList.space).contains($0) } ?? false
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(isTaken ? VortexColor.track : VortexColor.raised)
        .opacity(isTaken || isUnderPointer ? 1 : 0)
        .padding(.horizontal, CardMetrics.padding / 2)
        // Off the lines between the rows.
        .padding(.vertical, 2)
    }
  }
}
