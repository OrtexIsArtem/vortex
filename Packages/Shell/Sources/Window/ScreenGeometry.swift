import AppKit
import VortexCore

/// Pure geometry of the notch and the window around it.
/// All rects are in global screen coordinates with the origin at the bottom left, as in AppKit.
enum ScreenGeometry {
  /// The notch of a screen, derived from its unobscured top corners; nil when the screen has no notch.
  static func notchRect(
    screenFrame: CGRect,
    topInset: CGFloat,
    leftAreaWidth: CGFloat?,
    rightAreaWidth: CGFloat?
  ) -> CGRect? {
    guard topInset > 0, let leftAreaWidth, let rightAreaWidth else { return nil }
    let width = screenFrame.width - leftAreaWidth - rightAreaWidth
    guard width > 0 else { return nil }
    return CGRect(x: screenFrame.minX + leftAreaWidth, y: screenFrame.maxY - topInset, width: width, height: topInset)
  }

  /// The window hanging from the notch, its top edge at the top of the screen, wide enough for the concave shoulders
  /// on both sides, at its size for this notch's width (wider on a wide notch). The regular window is centered on the
  /// notch; the large one keeps its left edge and grows right, moving left only as far as the visible area needs. The
  /// sidebar's second column (`sidebarExtra`) widens either by half a column at each side, so the regular one stays
  /// centered on the notch.
  static func notchWindowFrame(
    notch: CGRect,
    screenFrame: CGRect,
    visibleFrame: CGRect,
    size: WindowSize,
    sidebarExtra: CGFloat = 0,
    shoulder: CGFloat
  ) -> CGRect {
    let regular = WindowSize.regular.size(notchWidth: notch.width).width + sidebarExtra
    let regularX = notch.midX - (regular + shoulder * 2) / 2
    let content = size.size(notchWidth: notch.width)
    let width = content.width + sidebarExtra + shoulder * 2
    let x = size == .regular ? regularX : max(min(regularX, visibleFrame.maxX - width), visibleFrame.minX)
    return CGRect(x: x, y: screenFrame.maxY - content.height, width: width, height: content.height)
  }

  /// Between the menu bar and what drops from it, and between that and the visible area's sides.
  static let menuBarGap: CGFloat = 6
  static let menuBarMargin: CGFloat = 8

  /// The window under the menu bar icon on screens without a notch, kept inside the visible area: the regular window
  /// is centered under the icon, the large one keeps its left edge and grows right as far as there is room. The
  /// sidebar's second column (`sidebarExtra`) widens either by half a column at each side, so the regular one stays
  /// centered under the icon; where the visible area stops one side, the other takes the whole column.
  static func menuBarWindowFrame(
    anchor: CGRect,
    visibleFrame: CGRect,
    size: WindowSize,
    sidebarExtra: CGFloat = 0,
    gap: CGFloat = menuBarGap,
    margin: CGFloat = menuBarMargin
  ) -> CGRect {
    let regular = WindowSize.regular.size.width + sidebarExtra
    let regularX = min(max(anchor.midX - regular / 2, visibleFrame.minX + margin), visibleFrame.maxX - margin - regular)
    let content = size.size
    let width = content.width + sidebarExtra
    let x = max(min(regularX, visibleFrame.maxX - margin - width), visibleFrame.minX + margin)
    return CGRect(x: x, y: visibleFrame.maxY - gap - content.height, width: width, height: content.height)
  }

  /// Where the notch cuts into the window's content (the window without its shoulders), in the content's coordinates
  /// with the origin at the top left.
  static func notchCutout(notch: CGRect, windowFrame: CGRect, shoulder: CGFloat) -> CGRect {
    CGRect(x: notch.minX - windowFrame.minX - shoulder, y: 0, width: notch.width, height: notch.height)
  }

  /// The closed notch with ears of the given width on both sides; just the notch when there are no ears.
  static func earsFrame(notch: CGRect, earWidth: CGFloat, shoulder: CGFloat) -> CGRect {
    guard earWidth > 0 else { return notch }
    return notch.insetBy(dx: -(earWidth + shoulder), dy: 0)
  }
}

/// Where a card or a line of news comes out on a display.
enum CardPlace: Equatable {
  /// Hanging from the closed notch, each of whose ears is `earWidth` wide.
  case notch(CGRect, earWidth: CGFloat)
  /// Under the menu bar icon, on a display without a notch.
  case menuBar(icon: CGRect, visibleFrame: CGRect)

  var notch: CGRect? {
    if case let .notch(notch, _) = self { notch } else { nil }
  }

  var notchHeight: CGFloat { notch?.height ?? 0 }

  var cardWidth: CGFloat { width(CardMetrics.width) }
  /// The same whatever a line says: rewritten while it is out, it changes only its words.
  var lineWidth: CGFloat { width(CardMetrics.lineWidth) }

  /// There is room at both sides of a wide notch, and wide ears lie on the straight top edge.
  private func width(_ width: CGFloat) -> CGFloat {
    guard case let .notch(notch, earWidth) = self else { return width }
    let ears = ScreenGeometry.earsFrame(notch: notch, earWidth: earWidth, shoulder: VortexMetrics.shoulder)
    return max(width + max(0, notch.width - CardMetrics.notchWidth), ears.width + 2 * VortexMetrics.windowCornerRadius)
  }

  /// The panel's frame on the screen for content of this size: centered on the notch, its top edge at the top of the
  /// screen, with the shoulders on both sides; or centered under the icon as far as the visible area allows.
  func frame(for size: CGSize) -> CGRect {
    switch self {
    case let .notch(notch, _):
      let width = size.width + 2 * VortexMetrics.shoulder
      return CGRect(x: notch.midX - width / 2, y: notch.maxY - size.height, width: width, height: size.height)
    case let .menuBar(icon, visible):
      let right = visible.maxX - ScreenGeometry.menuBarMargin - size.width
      let x = min(max(icon.midX - size.width / 2, visible.minX + ScreenGeometry.menuBarMargin), right)
      return CGRect(x: x, y: visible.maxY - ScreenGeometry.menuBarGap - size.height, width: size.width, height: size.height)
    }
  }

  /// What content of this size grows out of, in its own coordinates: the closed notch with its ears, or a drop right
  /// under the icon.
  func bud(for size: CGSize) -> CGRect {
    switch self {
    case let .notch(notch, earWidth):
      let width = notch.width + earWidth * 2
      return CGRect(x: (size.width - width) / 2, y: 0, width: width, height: notch.height)
    case let .menuBar(icon, _):
      let drop = CGSize(width: 60, height: 20)
      let x = icon.midX - frame(for: size).minX - drop.width / 2
      return CGRect(origin: CGPoint(x: min(max(x, 0), size.width - drop.width), y: 0), size: drop)
    }
  }

  var hasEars: Bool {
    if case let .notch(_, earWidth) = self { earWidth > 0 } else { false }
  }

  /// The same place, with the ears its notch has now.
  func with(earWidth: CGFloat) -> CardPlace {
    if case let .notch(notch, _) = self { .notch(notch, earWidth: earWidth) } else { self }
  }
}

#if DEBUG
  extension ScreenGeometry {
    /// QA's window out of a notch `notchSize` big, which opens off the displays: placed as `notchWindowFrame` places it
    /// on a display with room for it at either side of the notch, so no clamp applies. Its frame from the origin, and
    /// where the notch cuts into its content.
    static func qaNotchWindow(
      notchSize: CGSize,
      size: WindowSize,
      sidebarExtra: CGFloat
    ) -> (frame: CGRect, cutout: CGRect) {
      let shoulder = VortexMetrics.shoulder
      let room = size.size(notchWidth: notchSize.width).width + sidebarExtra + shoulder * 2
      // The notch at the top of the display, the window's whole width free at either side of it.
      let notch = CGRect(origin: CGPoint(x: room, y: 0), size: notchSize)
      let display = CGRect(x: 0, y: 0, width: room * 2 + notchSize.width, height: notchSize.height)
      let frame = notchWindowFrame(
        notch: notch,
        screenFrame: display,
        visibleFrame: display,
        size: size,
        sidebarExtra: sidebarExtra,
        shoulder: shoulder
      )
      return (CGRect(origin: .zero, size: frame.size), notchCutout(notch: notch, windowFrame: frame, shoulder: shoulder))
    }
  }
#endif

extension NSScreen {
  var displayID: CGDirectDisplayID {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
  }

  /// The hardware notch of this screen, nil when there is none.
  var notchRect: CGRect? {
    ScreenGeometry.notchRect(
      screenFrame: frame,
      topInset: safeAreaInsets.top,
      leftAreaWidth: auxiliaryTopLeftArea?.width,
      rightAreaWidth: auxiliaryTopRightArea?.width
    )
  }
}
