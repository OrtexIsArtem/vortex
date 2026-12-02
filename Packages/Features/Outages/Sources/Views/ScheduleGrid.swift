import SwiftUI
import VortexCore

/// A day as 24 hour rows in three columns of eight, each row split into its two half-hours; the current hour is
/// outlined.
struct ScheduleGrid: View {
  let slots: [SlotState]
  /// The current half-hour, on today's grid.
  let currentSlot: Int?

  var body: some View {
    HStack(alignment: .top, spacing: 18) {
      column(hours: 0..<8)
      column(hours: 8..<16)
      column(hours: 16..<24)
    }
  }

  private func column(hours: Range<Int>) -> some View {
    VStack(spacing: 2) {
      ForEach(hours, id: \.self) { hour in
        let isCurrent = currentSlot.map { $0 / 2 == hour } ?? false
        let time = String(format: "%02ld:00", hour)
        HStack(spacing: 8) {
          Text(verbatim: time)
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(isCurrent ? VortexColor.primaryText : VortexColor.tertiaryText)
            .frame(width: 34, alignment: .leading)
          HourBar(first: slots[hour * 2], second: slots[hour * 2 + 1], isCurrent: isCurrent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: time))
        .accessibilityValue(slots[hour * 2].label + Text(verbatim: ", ") + slots[hour * 2 + 1].label)
      }
    }
  }
}

/// An hour's two half-hours side by side, in their colours.
private struct HourBar: View {
  let first: SlotState
  let second: SlotState
  var isCurrent = false

  var body: some View {
    HStack(spacing: 2) {
      UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 4)
        .fill(first.color)
      UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
        .fill(second.color)
    }
    .frame(height: 12)
    .padding(2)
    .overlay {
      if isCurrent {
        RoundedRectangle(cornerRadius: 6).strokeBorder(VortexColor.primaryText, lineWidth: 1.5)
      }
    }
  }
}
