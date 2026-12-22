import Observation
import SwiftUI
import VortexCore
import VortexPlatform

/// State the window chrome animates: where the window is anchored, its size and whether it is expanded.
@MainActor
@Observable
final class WindowPresentationModel {
  /// Where the notch the window grows out of cuts into the content (the window without its shoulders), in the
  /// content's coordinates; nil when the window drops under the menu bar icon.
  var notch: CGRect?
  var isExpanded = false
  /// The size the content is laid out at.
  var size: WindowSize = .regular
  /// The sidebar's columns (`SidebarLayout`): the second widens the sidebar, at the content's left, and the window by as
  /// much, half at each side.
  var sidebarColumns = 1
  /// The width the window is drawn at, its shoulders not counted. It follows `size` with an animation, while the
  /// content already has its new size.
  var shownWidth: CGFloat = WindowSize.regular.size.width
  @ObservationIgnored var onNotchTapped: () -> Void = {}

  nonisolated init() {}

  /// What the sidebar's second column adds to the window, half at each side.
  var sidebarExtra: CGFloat { SidebarLayout.extraWidth(columns: sidebarColumns) }

  /// `size` in points on the notch the window grows out of, wider on a wide one; without a notch, the plain size. Wider
  /// still by the sidebar's second column.
  var contentSize: CGSize {
    let size = size.size(notchWidth: notch?.width)
    return CGSize(width: size.width + sidebarExtra, height: size.height)
  }
}

/// The window around the shell's content: morphs out of the notch, or drops under the menu bar icon.
struct WindowChromeView: View {
  let model: WindowPresentationModel
  let content: AnyView
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let size = model.contentSize
    let notch = model.notch
    let isExpanded = model.isExpanded
    let shoulder = notch == nil ? 0 : VortexMetrics.shoulder

    // `content` keeps the same place in the view tree for both placements, so moving between
    // displays never rebuilds a tab or loses its state. It is laid out from the window's left edge, which stays put
    // as the window grows right: content wider than the window for a moment, as Home is while its editor's panel waits
    // for the window to grow, runs past the right edge instead of pushing the sidebar out left.
    content
      .frame(width: size.width, height: size.height, alignment: .topLeading)
      .environment(\.notchCutout, notch)
      .environment(\.sidebarColumns, model.sidebarColumns)
      .environment(\.isWindowOpen, isExpanded)
      .fadesInWindow(isExpanded, reduceMotion: reduceMotion)
      .padding(.leading, shoulder)
      // The window as drawn: as wide as `shownWidth`, which catches up with a new size.
      .frame(width: model.shownWidth + shoulder * 2, height: size.height, alignment: .topLeading)
      .background(VortexColor.windowBackground)
      .overlay(alignment: .topLeading) {
        if let notch {
          // A button rather than a tap gesture: in a window opened by hover, which has no keyboard focus yet, the first
          // click reaches buttons only.
          Button {
            model.onNotchTapped()
          } label: {
            UnevenRoundedRectangle(
              bottomLeadingRadius: VortexMetrics.notchCornerRadius,
              bottomTrailingRadius: VortexMetrics.notchCornerRadius
            )
            .fill(VortexColor.notch)
            .frame(width: notch.width, height: notch.height)
            .contentShape(Rectangle())
          }
          .buttonStyle(NotchButtonStyle())
          // Under the hardware notch a focus ring can't be seen: Tab skips it.
          .focusable(false)
          .accessibilityHidden(true)
          .padding(.leading, shoulder + notch.minX)
        }
      }
      .windowOutline(notch: notch, isExpanded: isExpanded, reduceMotion: reduceMotion)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// What the window and the cards at the notch share as they come and go.
extension View {
  /// The content shows once its outline has room for it, and goes before the outline does.
  func fadesInWindow(_ isExpanded: Bool, reduceMotion: Bool) -> some View {
    opacity(isExpanded ? 1 : 0)
      .animation(isExpanded ? .easeOut(duration: 0.2).delay(reduceMotion ? 0 : 0.1) : .easeIn(duration: 0.1), value: isExpanded)
  }

  /// The outline that grows out of the notch, where `notch` cuts into the content; nil drops it under the menu bar.
  func windowOutline(notch: CGRect?, isExpanded: Bool, reduceMotion: Bool) -> some View {
    clipShape(WindowShape(progress: reduceMotion || isExpanded ? 1 : 0, notch: notch))
      .overlay {
        if notch == nil {
          RoundedRectangle(cornerRadius: VortexMetrics.menuBarWindowCornerRadius, style: .continuous)
            .strokeBorder(VortexColor.line)
        }
      }
      // Out of the notch the shape itself animates; otherwise (and with Reduce Motion) the window fades.
      .scaleEffect(notch == nil && !isExpanded && !reduceMotion ? 0.96 : 1, anchor: .top)
      .opacity(isExpanded || (notch != nil && !reduceMotion) ? 1 : 0)
  }
}

/// How the window and the cards at the notch come and go: with a spring, or a fade where motion is reduced.
@MainActor
enum WindowMotion {
  static var opening: Animation {
    ReduceMotion.isOn ? .easeOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.82)
  }

  static var closing: Animation {
    ReduceMotion.isOn ? .easeIn(duration: 0.12) : .spring(response: 0.26, dampingFraction: 1)
  }
}

/// The notch stays black while it is pressed.
private struct NotchButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
  }
}

/// The window outline, in a rect as wide as the window with its shoulders. Out of a notch: the notch at progress 0,
/// where `notch` cuts into the content, and the full window with concave shoulders at progress 1. Under the menu bar:
/// a rounded rectangle.
struct WindowShape: Shape {
  var progress: CGFloat
  let notch: CGRect?

  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func path(in rect: CGRect) -> Path {
    guard let notch else {
      return RoundedRectangle(cornerRadius: VortexMetrics.menuBarWindowCornerRadius, style: .continuous).path(in: rect)
    }
    let shoulder = VortexMetrics.shoulder
    let p = min(max(progress, 0), 1)
    let notchLeft = rect.minX + shoulder + notch.minX
    let left = notchLeft + (rect.minX + shoulder - notchLeft) * p
    let right = notchLeft + notch.width + (rect.maxX - shoulder - notchLeft - notch.width) * p
    let height = notch.height + (rect.height - notch.height) * p
    let cornerRadius = VortexMetrics.notchCornerRadius
      + (VortexMetrics.windowCornerRadius - VortexMetrics.notchCornerRadius) * p
    return HangingShape(width: right - left, height: height, cornerRadius: cornerRadius, shoulder: shoulder * p, left: left)
      .path(in: rect)
  }
}

/// A shape hanging from the top edge, centered horizontally unless `left` places it: concave shoulders where it meets
/// the top edge, rounded bottom corners. Used for the window and for the notch with its ears.
struct HangingShape: Shape {
  var width: CGFloat
  var height: CGFloat
  var cornerRadius: CGFloat
  var shoulder: CGFloat
  /// Where its left edge is, without the shoulder; nil centers it.
  var left: CGFloat?

  func path(in rect: CGRect) -> Path {
    let left = left ?? rect.midX - width / 2
    let right = left + width
    let radius = min(cornerRadius, width / 2, height / 2)
    var path = Path()
    path.move(to: CGPoint(x: left - shoulder, y: 0))
    path.addArc(tangent1End: CGPoint(x: left, y: 0), tangent2End: CGPoint(x: left, y: height), radius: shoulder)
    path.addArc(tangent1End: CGPoint(x: left, y: height), tangent2End: CGPoint(x: right, y: height), radius: radius)
    path.addArc(tangent1End: CGPoint(x: right, y: height), tangent2End: CGPoint(x: right, y: 0), radius: radius)
    path.addArc(tangent1End: CGPoint(x: right, y: 0), tangent2End: CGPoint(x: right + shoulder, y: 0), radius: shoulder)
    path.addLine(to: CGPoint(x: right + shoulder, y: 0))
    path.closeSubpath()
    return path
  }
}
