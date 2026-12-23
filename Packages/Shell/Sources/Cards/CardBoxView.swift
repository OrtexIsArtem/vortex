import SwiftUI
import VortexCore

/// What is asked, word for word, in a frame: all of it where there is room, otherwise it scrolls and says so. Under it
/// stands what is dangerous about it.
struct CardBoxView: View {
  let box: NotchCard.Box
  /// All of it is in sight, or its end.
  let read: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Self.spacing) {
      ViewThatFits(in: .vertical) {
        // More lines never fit, and to find that out with 200 of them takes a tenth of a second.
        if box.lines.count <= 30 {
          text
            .background { frame }
            .onAppear(perform: read)
        }
        VStack(alignment: .leading, spacing: Self.spacing) {
          CardScroll(atEnd: read) { text }
            .background { frame }
          Text("Lines: \(box.lines.count) — scroll to read it all", bundle: .module)
            .font(.system(size: 11.5))
            .foregroundStyle(VortexColor.tertiaryText)
        }
      }
      if let warning = box.warning {
        HStack(alignment: .firstTextBaseline, spacing: Self.spacing) {
          WarningMark()
          Text(verbatim: warning)
        }
        .font(.system(size: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Careful: \(warning)", bundle: .module))
      }
    }
  }

  private static let spacing: CGFloat = 6

  private var frame: some View {
    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(VortexColor.raised)
  }

  /// Never cut, whatever the room.
  private var text: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(box.lines.indices, id: \.self) { index in
        let line = box.lines[index]
        HStack(alignment: .firstTextBaseline, spacing: Self.spacing) {
          if let mark = line.kind.mark {
            Text(verbatim: mark)
          } else if box.lines.count > 1 {
            // The rest of a long line has none: it can't pass for the next one, nor the next one for its rest.
            Text(verbatim: "│")
              .foregroundStyle(VortexColor.tertiaryText)
              .accessibilityHidden(true)
          }
          // An empty line keeps its height.
          Text(verbatim: line.text.isEmpty ? " " : line.text)
        }
        .foregroundStyle(line.kind.color)
      }
    }
    .font(.system(size: 11.5, design: .monospaced))
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .accessibilityElement(children: .combine)
  }
}

extension NotchCard.Box.Line.Kind {
  fileprivate var mark: String? {
    switch self {
    case .plain: nil
    case .removed: "−"
    case .added: "+"
    case .place: "→"
    }
  }

  fileprivate var color: Color {
    switch self {
    case .plain: VortexColor.secondaryText
    case .removed: VortexColor.tertiaryText
    case .added, .place: VortexColor.primaryText
    }
  }
}

/// What doesn't fit on a card scrolls, and at the lower edge fades as long as there is more.
struct CardScroll<Content: View>: View {
  /// Its end is in sight.
  var atEnd: () -> Void = {}
  @ViewBuilder let content: Content

  private static var fade: CGFloat { 20 }

  var body: some View {
    ScrollView {
      content
        .padding(.bottom, Self.fade)
        .onGeometryChange(for: Bool.self) { content in
          content.bounds(of: .scrollView).map { $0.maxY >= content.size.height - 1 } ?? false
        } action: { isAtEnd in
          if isAtEnd { atEnd() }
        }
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
