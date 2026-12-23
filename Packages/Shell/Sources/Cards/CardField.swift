import SwiftUI
import VortexCore

/// The line where the answers stood. The person writes in it: Return or the arrow sends, Esc or `‹` lead back to the
/// answers. What he has written and nobody takes any more stands in it for him to copy.
struct CardField: View {
  let page: CardPage
  let send: (NotchCardsFeature.Action) -> Void

  var body: some View {
    HStack(alignment: .bottom, spacing: 0) {
      if page.isWriting { back }
      HStack(alignment: .bottom, spacing: 0) {
        words
          .padding(.vertical, 10)
          .padding(.leading, 14)
        button
      }
      .background(VortexColor.raised, in: .rect(cornerRadius: 18, style: .continuous))
      .padding(.vertical, 4)
    }
  }

  /// 44 pt to click at from the card's edge on, though it takes 32 of the row.
  private var back: some View {
    Button { send(.writingEnded) } label: {
      Image(systemName: "chevron.left")
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(VortexColor.secondaryText)
        .padding(.leading, CardMetrics.padding)
        .frame(width: 32 + CardMetrics.padding, height: VortexMetrics.hitTarget, alignment: .leading)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Back", bundle: .module))
    .modifier(AmongAnswers(request: page.id))
    .padding(.leading, -CardMetrics.padding)
  }

  @ViewBuilder private var words: some View {
    if page.isWriting {
      CardTextView(text: page.draft, onChange: { send(.typed(page.id, $0)) }, onReturn: finish)
        .overlay(alignment: .topLeading) {
          if page.draft.isEmpty {
            Text("Your answer", bundle: .module)
              .font(.system(size: 13))
              .foregroundStyle(VortexColor.tertiaryText)
              .allowsHitTesting(false)
              .accessibilityHidden(true)
          }
        }
    } else {
      Text(verbatim: page.draft)
        .font(.system(size: 13))
        .lineLimit(4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var button: some View {
    Button(action: page.takesWords ? finish : { send(.copyPressed(page.id)) }) {
      Image(systemName: page.takesWords ? "arrow.up" : page.isDraftCopied ? "checkmark" : "doc.on.doc")
        .font(.system(size: page.takesWords ? 13 : 11, weight: .bold))
        .foregroundStyle(page.hasWords ? VortexColor.onAccent : VortexColor.tertiaryText)
        .frame(width: 28, height: 28)
        .background(Circle().fill(page.hasWords ? VortexColor.accent : VortexColor.track))
        .padding(4)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!page.hasWords)
    .accessibilityLabel(page.takesWords ? Text("Send", bundle: .module) : Text("Copy", bundle: .module))
  }

  /// Its button's id is its feature's; the rules know what a press on it means while he writes.
  private func finish() {
    if let write = page.card.buttons.first(where: { $0.kind == .write }) { send(.buttonPressed(page.id, button: write.id)) }
  }
}
