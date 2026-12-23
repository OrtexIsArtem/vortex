import SwiftUI
import VortexCore

/// The rows of a card, one under another, and what it says under them. What doesn't fit scrolls, and ends within a row: so
/// it shows that there is more.
struct CardList: View {
  /// Where the pointer is on the card, as `CardPanelModel` knows it.
  static let space = NamedCoordinateSpace.named("card")

  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void

  /// At the lower edge what there is more of fades.
  private static let fade: CGFloat = 20

  var body: some View {
    ViewThatFits(in: .vertical) {
      list
      EndWithinARow {
        ScrollView {
          list.padding(.bottom, Self.fade)
        }
        .scrollIndicators(.never)
        .mask {
          VStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
          }
        }
      }
    }
  }

  private var list: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(page.card.rows) { row in
        CardListRow(row: row, request: page.id) { send(.buttonPressed(page.id, button: row.id)) }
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
}

/// Leaves its one view as many whole rows as there is room for, and of one more just the words, which fade there.
private struct EndWithinARow: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let (row, words) = (VortexMetrics.hitTarget, CGFloat(32))
    let height = proposal.height.map { max((($0 - words) / row).rounded(.down) * row + words, 0) }
    return subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}

/// `Fix the login tests  server      waits 3 min`: the title is cut first, the rest never.
private struct CardListRow: View {
  let row: NotchCard.Row
  let request: NotchCardsFeature.Request.ID
  let press: () -> Void
  @Environment(CardPanelModel.self) private var panel: CardPanelModel?
  @Environment(\.cardStage) private var stage

  var body: some View {
    Group {
      if row.isButton {
        Button(action: press) { label.background { fill } }
          .buttonStyle(.plain)
      } else {
        label.accessibilityElement(children: .combine)
      }
    }
    .modifier(AmongAnswers(request: request, id: row.id))
  }

  private var label: some View {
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
    .font(.system(size: 12))
    .foregroundStyle(VortexColor.secondaryText)
    .lineLimit(1)
    .padding(.horizontal, CardMetrics.padding)
    .frame(height: VortexMetrics.hitTarget)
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
