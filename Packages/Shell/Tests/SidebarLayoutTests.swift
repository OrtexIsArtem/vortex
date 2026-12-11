import CoreGraphics
import Testing
import VortexCore

@testable import VortexShell

/// The sidebar's columns (`SidebarLayout`): two only while its feature icons don't fit one and the user chose two.
struct SidebarLayoutTests {
  /// One column holds six feature icons in the 440 pt window: under the 52 pt header, above the catalog's and Settings'
  /// icons and the 16 pt margin, each icon 44 pt with 2 pt between.
  @Test
  func oneColumnHoldsSixFeatureIcons() {
    #expect(SidebarLayout.oneColumnCapacity == 6)
    #expect(!SidebarLayout.showsArrow(icons: 6))
    #expect(SidebarLayout.showsArrow(icons: 7))
  }

  @Test
  func twoColumnsOnlyWhileTheIconsDontFitOneAndTheUserChoseTwo() {
    #expect(SidebarLayout.columns(icons: 8, twoChosen: true) == 2)
    #expect(SidebarLayout.columns(icons: 8, twoChosen: false) == 1)
    #expect(SidebarLayout.columns(icons: 6, twoChosen: true) == 1)
    #expect(SidebarLayout.columns(icons: 0, twoChosen: true) == 1)
  }

  /// The second column is an icon and the room before it, so the sidebar keeps its margins; the window grows by as much.
  @Test
  func theSecondColumnWidensTheSidebarByAnIconAndTheRoomBeforeIt() {
    #expect(SidebarLayout.width(columns: 1) == VortexMetrics.sidebarWidth)
    #expect(SidebarLayout.width(columns: 2) == VortexMetrics.sidebarWidth + VortexMetrics.hitTarget + 2)
    #expect(SidebarLayout.extraWidth(columns: 1) == 0)
    #expect(SidebarLayout.extraWidth(columns: 2) == VortexMetrics.hitTarget + 2)
  }

  /// The arrow at the sidebar's top is an expand control: two chevrons pointing out, ‹ ›, in one column, and in, › ‹, in
  /// two.
  @MainActor
  @Test
  func theArrowsChevronsPointOutInOneColumnAndInInTwo() {
    #expect(SidebarArrow.chevrons(columns: 1) == ["chevron.left", "chevron.right"])
    #expect(SidebarArrow.chevrons(columns: 2) == ["chevron.right", "chevron.left"])
  }
}
