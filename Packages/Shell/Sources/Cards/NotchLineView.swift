import SwiftUI
import VortexCore

/// A line of news under the notch: one or two rows of text, all of it one button.
struct NotchLineView: View {
  let line: NotchLine
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      VStack(spacing: 2) {
        Text(verbatim: line.title)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(VortexColor.primaryText)
        if let text = line.text {
          Text(verbatim: text)
            .font(.system(size: 11.5))
            .foregroundStyle(VortexColor.secondaryText)
        }
      }
      .lineLimit(1)
      .padding(.horizontal, 24)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, minHeight: VortexMetrics.hitTarget)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}
