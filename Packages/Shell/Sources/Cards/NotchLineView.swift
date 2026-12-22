import SwiftUI
import VortexCore

/// A line of news under the notch: one or two rows of text, all of it one button.
struct NotchLineView: View {
  let line: NotchLine
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      VStack(spacing: 0) {
        CardRow(turn: 0) {
          Text(verbatim: line.title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(VortexColor.primaryText)
            .cardWords(line.title, turn: 0)
        }
        CardRow(turn: 1) {
          if let text = line.text {
            Text(verbatim: text)
              .font(.system(size: 11.5))
              .foregroundStyle(VortexColor.secondaryText)
              .padding(.top, 2)
              .cardWords(text, turn: 1)
          }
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
