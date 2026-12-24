import AppKit
import Observation
import SwiftUI
import VortexCore

/// What the closed notch shows: the notch size and the ears around it.
@MainActor
@Observable
final class EarsModel {
  var notchSize: CGSize = .zero
  var earWidth: CGFloat = 0
  var ears = NotchEars()
  /// Grows by one for every flash, see `NotchIndicator.flash`.
  var flashes = 0
  var flashColor = ColorValue.white

  nonisolated init() {}
}

/// The closed notch with the indicators of features on both sides of the cutout.
struct NotchEarsView: View {
  let model: EarsModel
  /// Brightness of the flash an indicator asked for.
  @State private var flash = 0.0

  var body: some View {
    let hasEars = model.earWidth > 0
    let shape = HangingShape(
      width: model.notchSize.width + model.earWidth * 2,
      height: model.notchSize.height,
      cornerRadius: hasEars ? EarsMetrics.cornerRadius : VortexMetrics.notchCornerRadius,
      shoulder: hasEars ? VortexMetrics.shoulder : 0
    )
    // As a card comes their black may be wider for a moment (`CardMotion.earsStay`).
    let earWidth = EarsMetrics.earWidth(for: model.ears)
    let toNotch = (model.notchSize.width + earWidth) / 2
    HStack(spacing: 0) {
      EarItems(items: model.ears.left, tint: model.ears.leftTint, home: model.ears.isMarkLeft ? toNotch : nil)
        .frame(width: earWidth)
      Color.clear
        .frame(width: model.notchSize.width)
      EarItems(items: model.ears.right, tint: model.ears.rightTint, home: model.ears.isMarkRight ? -toNotch : nil)
        .frame(width: earWidth)
    }
    .frame(
      width: model.notchSize.width + (model.earWidth + (hasEars ? VortexMetrics.shoulder : 0)) * 2, height: model.notchSize.height
    )
    .background {
      shape.fill(VortexColor.notch)
      shape.fill(model.flashColor.color.opacity(flash))
    }
    // Below it the panel may have room for the paws of the one who waits.
    .frame(maxHeight: .infinity, alignment: .top)
    .environment(\.colorScheme, .dark)
    .accessibilityHidden(true)
    .onChange(of: model.flashes) {
      withAnimation(.easeOut(duration: 0.12)) {
        flash = 0.3
      } completion: {
        withAnimation(.easeIn(duration: 0.6)) { flash = 0 }
      }
    }
  }
}

private struct EarItems: View {
  let items: [NotchIndicator.Item]
  /// The color of the symbols, as an alert's level; the text keeps the notch's own.
  let tint: ColorValue?
  /// The mark of requests that wait: the one who waits looks over the notch's lower edge in place of its symbol. How far
  /// the middle of the notch is from there.
  let home: CGFloat?
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: EarsMetrics.spacing) {
      ForEach(Array(items.enumerated()), id: \.offset) { _, item in
        switch item {
        case let .symbol(name):
          if let home, let mood = NotchBuddyView.Mood(rawValue: name) {
            NotchBuddyView(cue: .init(mood: mood), home: CGSize(width: home, height: 0))
              .frame(width: EarsMetrics.iconWidth)
              .frame(maxHeight: .infinity, alignment: .bottom)
              .transition(EarChange(comesByItself: !reduceMotion))
          } else {
            Image(systemName: name)
              .font(EarsMetrics.font)
              .frame(width: EarsMetrics.iconWidth)
              .foregroundStyle(tint?.color ?? VortexColor.notchText)
              .transition(EarChange())
          }
        case let .text(text):
          Text(verbatim: text)
            .font(EarsMetrics.font)
            .transition(EarChange())
        case let .progress(value):
          ProgressRing(value: value)
            .frame(width: EarsMetrics.iconWidth, height: EarsMetrics.iconWidth)
            .transition(EarChange())
        }
      }
    }
    .foregroundStyle(VortexColor.notchText)
    .lineLimit(1)
  }
}

/// As a card comes or goes, what leaves an ear is gone before anything moves there, and what comes waits until that has
/// passed.
private struct EarChange: Transition {
  var comesByItself = false

  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .opacity(phase.isIdentity || comesByItself && phase == .willAppear ? 1 : 0)
      .transaction {
        $0.animation = $0.animation.map { phase == .didDisappear ? CardMotion.rowOut : $0.delay(CardMotion.earDelay) }
      }
      .geometryGroup()
  }
}

private struct ProgressRing: View {
  let value: Double

  var body: some View {
    ZStack {
      Circle().stroke(VortexColor.notchTrack, lineWidth: 2)
      Circle()
        .trim(from: 0, to: min(max(value, 0), 1))
        .stroke(VortexColor.notchText, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        .rotationEffect(.degrees(-90))
    }
    .padding(1)
  }
}

/// Widths of the ears, measured with the same font the view uses, so the panel fits them exactly.
@MainActor
enum EarsMetrics {
  static let padding: CGFloat = 14
  static let spacing: CGFloat = 6
  static let iconWidth: CGFloat = 16
  nonisolated static let cornerRadius: CGFloat = 14
  /// How far the paws of the one who waits hang below the notch.
  nonisolated static let paws: CGFloat = 4
  static let font = Font.system(size: 13, weight: .medium).monospacedDigit()
  private static let measuringFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)

  static func width(of items: [NotchIndicator.Item]) -> CGFloat {
    guard !items.isEmpty else { return 0 }
    let widths = items.map { item -> CGFloat in
      switch item {
      case .symbol, .progress:
        iconWidth
      case let .text(text):
        ceil((text as NSString).size(withAttributes: [.font: measuringFont]).width)
      }
    }
    return widths.reduce(0, +) + spacing * CGFloat(items.count - 1)
  }

  /// Both ears get the same width, so the cutout stays centered.
  static func earWidth(for ears: NotchEars) -> CGFloat {
    guard !ears.isEmpty else { return 0 }
    return max(width(of: ears.left), width(of: ears.right)) + padding * 2
  }
}

extension NotchEars {
  fileprivate var isMarkLeft: Bool { leftFeature == NotchCardsFeature.Mark.ear }
  fileprivate var isMarkRight: Bool { rightFeature == NotchCardsFeature.Mark.ear }
  /// The one who waits stands in an ear.
  var hasMark: Bool { isMarkLeft || isMarkRight }
}
