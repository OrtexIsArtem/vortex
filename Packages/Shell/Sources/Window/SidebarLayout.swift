import SwiftUI
import VortexCore

/// The sidebar's icons in one column, or in two while the feature icons don't fit one and the user chose two with the
/// arrow at its top (`ShellSettings.twoColumnSidebar`). The second column widens the window by half a column at each
/// side, so the tab keeps its size and the regular window stays centered on the notch or under the menu bar icon.
enum SidebarLayout {
  /// The room between two icons, down and across.
  static let spacing: CGFloat = 2
  /// The room under the last icons.
  static let bottomMargin: CGFloat = 16

  /// The feature icons one column holds: what the window's height leaves under the header, above the margin and the
  /// catalog's and Settings' icons, each icon with the room before it. Six in the 440 pt window.
  static var oneColumnCapacity: Int {
    let icon = VortexMetrics.hitTarget + spacing
    let room = VortexMetrics.windowSize.height - VortexMetrics.headerHeight - bottomMargin - 2 * icon
    return Int((room + spacing) / icon)
  }

  /// The arrow shows while the feature icons don't fit one column.
  static func showsArrow(icons: Int) -> Bool {
    icons > oneColumnCapacity
  }

  /// Two columns only while the arrow shows and the user chose two.
  static func columns(icons: Int, twoChosen: Bool) -> Int {
    showsArrow(icons: icons) && twoChosen ? 2 : 1
  }

  /// The sidebar's width: one column of icons with its margins, and an icon and the room before it for the second.
  static func width(columns: Int) -> CGFloat {
    VortexMetrics.sidebarWidth + extraWidth(columns: columns)
  }

  /// What the columns past the first add to the sidebar, and to the window, half at each side.
  static func extraWidth(columns: Int) -> CGFloat {
    CGFloat(max(columns - 1, 0)) * (VortexMetrics.hitTarget + spacing)
  }
}

extension EnvironmentValues {
  /// The sidebar's columns as the window has them now (`WindowPresentationModel.sidebarColumns`): the sidebar widens as
  /// the window does, never a moment before it.
  @Entry var sidebarColumns = 1
}
