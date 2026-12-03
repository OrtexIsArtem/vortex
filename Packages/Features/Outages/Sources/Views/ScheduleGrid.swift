import SwiftUI
import VortexCore

/// A day as 24 hour rows in three columns of eight, each row split into its two half-hours; the current hour is
/// outlined. The bars share the height the grid is given evenly, each 12 pt tall at least and 22 at most.
struct ScheduleGrid: View {
  let slots: [SlotState]
  /// The current half-hour, on today's grid.
  let currentSlot: Int?

  var body: some View {
    GeometryReader { proxy in
      // The bars share what the rows' paddings and gaps leave, in whole points so every bar is drawn alike.
      let barHeight = ((proxy.size.height - Self.columnHeight(barHeight: 0)) / 8).rounded(.down)
      HStack(alignment: .top, spacing: 18) {
        column(hours: 0..<8, barHeight: barHeight)
        column(hours: 8..<16, barHeight: barHeight)
        column(hours: 16..<24, barHeight: barHeight)
      }
    }
    .frame(minHeight: Self.columnHeight(barHeight: 12), maxHeight: Self.columnHeight(barHeight: 22))
  }

  /// A column's height: eight rows, each a bar with 2 pt around it, 2 pt apart.
  private static func columnHeight(barHeight: CGFloat) -> CGFloat {
    8 * (barHeight + 4) + 7 * 2
  }

  private func column(hours: Range<Int>, barHeight: CGFloat) -> some View {
    VStack(spacing: 2) {
      ForEach(hours, id: \.self) { hour in
        let isCurrent = currentSlot.map { $0 / 2 == hour } ?? false
        let time = String(format: "%02ld:00", hour)
        HStack(spacing: 8) {
          Text(verbatim: time)
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(isCurrent ? VortexColor.primaryText : VortexColor.tertiaryText)
            .frame(width: 34, alignment: .leading)
          HourBar(first: slots[hour * 2], second: slots[hour * 2 + 1], height: barHeight, isCurrent: isCurrent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: time))
        .accessibilityValue(slots[hour * 2].label + Text(verbatim: ", ") + slots[hour * 2 + 1].label)
      }
    }
  }
}

/// An hour's two half-hours side by side, in their colours, rounded by a third of their height.
private struct HourBar: View {
  let first: SlotState
  let second: SlotState
  let height: CGFloat
  var isCurrent = false

  var body: some View {
    let radius = height / 3
    HStack(spacing: 2) {
      UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: radius)
        .fill(first.color)
      UnevenRoundedRectangle(bottomTrailingRadius: radius, topTrailingRadius: radius)
        .fill(second.color)
    }
    .frame(height: height)
    .padding(2)
    .overlay {
      if isCurrent {
        // Round with the bar, 2 pt out.
        RoundedRectangle(cornerRadius: radius + 2).strokeBorder(VortexColor.primaryText, lineWidth: 1.5)
      }
    }
  }
}
