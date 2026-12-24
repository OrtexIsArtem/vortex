import SwiftUI
import VortexCore

/// `5 hours ━━━━── 72%  Week ━━━━━━ 91%`, and the note beside them, or below where it doesn't fit. Those with a note of
/// their own stand one under another.
struct CardMeters: View {
  let card: NotchCard

  var body: some View {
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

  /// More than within a meter.
  private static let betweenMeters: CGFloat = 10
}

extension NotchCard.Meter {
  fileprivate var percent: Text? {
    value.map { Text($0, format: .percent.precision(.fractionLength(0))) }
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
