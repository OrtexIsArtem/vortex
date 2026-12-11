import Testing
import VortexCore

@testable import FeatureShelf

@MainActor
struct ShelfModuleTests {
  /// The shelf's files widget prefers the large size, which Add to Home and Home's default first layout take, and also
  /// fits a medium or a wide one.
  @Test
  func theFilesWidgetIsLargeMediumOrWide() {
    let widgets = ShelfModule.makeHomeWidgets()
    #expect(HomeWidget.problems(widgets, feature: ShelfModule.id).isEmpty)
    #expect(widgets.map(\.id) == ["shelf.files"])
    #expect(widgets.first?.place == .grid([.large, .medium, .wide]))
  }

  /// Home's editor shows the widget's sample, files, a text and a link as the shelf's tiles draw them, at each of its
  /// sizes: every client fails this test when it is called, and the sample calls none, so it never reads the shelf.
  @Test
  func theWidgetsSampleDrawsFromItsOwnFiles() throws {
    let widget = try #require(ShelfModule.makeHomeWidgets().first)
    #expect(widget.sampleProblems().isEmpty)
  }
}
