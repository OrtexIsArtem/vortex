import SwiftUI
import Testing

@testable import VortexCore

/// The grid Home lays widgets out on, and the rules a feature's widgets follow.
@MainActor
struct HomeWidgetTests {
  @Test
  func theFiveSizesCoverTheirCells() {
    #expect(HomeWidgetSize.small.points == CGSize(width: 143, height: 182))
    #expect(HomeWidgetSize.medium.points == CGSize(width: 298, height: 182))
    #expect(HomeWidgetSize.wide.points == CGSize(width: 608, height: 182))
    #expect(HomeWidgetSize.large.points == CGSize(width: 298, height: 376))
    #expect(HomeWidgetSize.full.points == CGSize(width: 608, height: 376))
    #expect(HomeWidgetSize.allCases.map(\.label) == ["1×1", "2×1", "4×1", "2×2", "4×2"])
  }

  /// Frames are in the area under the notch row, the tab's own width (the sidebar not counted).
  @Test
  func gridFramesFollowTheCells() {
    #expect(HomeGrid.frame(column: 2, row: 1, size: .small) == CGRect(x: 318, y: 194, width: 143, height: 182))
    #expect(HomeGrid.frame(column: 0, row: 0, size: .full) == CGRect(x: 8, y: 0, width: 608, height: 376))
  }

  @Test
  func aFeatureOffersAtMostTwoWidgetsOfOneToThreeSizes() {
    func widget(_ id: String, _ place: HomeWidgetPlace) -> HomeWidget {
      HomeWidget(id: id, feature: "clock", title: "Clock", place: place, view: EmptyView())
    }
    #expect(HomeWidget.problems([widget("clock.face", .grid([.small, .medium]))], feature: "clock").isEmpty)
    #expect(HomeWidget.problems([widget("clock.row", .notchRow), widget("clock.face", .grid([.large]))], feature: "clock").isEmpty)
    // Three widgets, no size, four sizes, a size twice, another feature's id, an id twice.
    let three = ["clock.a", "clock.b", "clock.c"].map { widget($0, .grid([.small])) }
    #expect(!HomeWidget.problems(three, feature: "clock").isEmpty)
    #expect(!HomeWidget.problems([widget("clock.a", .grid([]))], feature: "clock").isEmpty)
    #expect(!HomeWidget.problems([widget("clock.a", .grid([.small, .medium, .wide, .large]))], feature: "clock").isEmpty)
    #expect(!HomeWidget.problems([widget("clock.a", .grid([.small, .small]))], feature: "clock").isEmpty)
    #expect(!HomeWidget.problems([widget("timer.a", .grid([.small]))], feature: "clock").isEmpty)
    #expect(!HomeWidget.problems([widget("clock.a", .grid([.small])), widget("clock.a", .notchRow)], feature: "clock").isEmpty)
  }

  /// A widget may bring a sample of itself, for Home's editor; it has none unless it does.
  @Test
  func aWidgetMayBringASample() {
    let plain = HomeWidget(id: "clock.face", feature: "clock", title: "Clock", place: .grid([.small]), view: EmptyView())
    #expect(plain.sample == nil)
    let sampled = HomeWidget(
      id: "clock.face", feature: "clock", title: "Clock", place: .grid([.small]), view: EmptyView(), sample: Text("12:00")
    )
    #expect(sampled.sample != nil)
  }

  /// A click on a widget opens its feature's tab only where the widget says so: off unless it opts in.
  @Test
  func aWidgetOpensItsTabOnAClickOnlyWhenItOptsIn() {
    let plain = HomeWidget(id: "clock.face", feature: "clock", title: "Clock", place: .grid([.small]), view: EmptyView())
    #expect(!plain.opensTab)
    let opening = HomeWidget(
      id: "clock.face", feature: "clock", title: "Clock", place: .grid([.small]), opensTab: true, view: EmptyView()
    )
    #expect(opening.opensTab)
  }

  /// `sampleProblems` draws the sample at each size the widget offers, or in the notch row: a widget without one, or
  /// with one that draws nothing at one of its sizes, has a problem.
  @Test
  func aSampleDrawsAtEverySizeItsWidgetOffers() {
    func widget(_ place: HomeWidgetPlace, sample: (any View)?) -> HomeWidget {
      HomeWidget(id: "clock.face", feature: "clock", title: "Clock", place: place, view: EmptyView(), sample: sample)
    }
    #expect(widget(.grid([.small, .medium]), sample: Text("12:00")).sampleProblems().isEmpty)
    #expect(widget(.notchRow, sample: Text("12:00")).sampleProblems().isEmpty)
    #expect(widget(.grid([.small]), sample: nil).sampleProblems() == ["clock.face has no sample"])
    #expect(widget(.grid([.small]), sample: Color.clear).sampleProblems() == ["clock.face draws nothing at 1×1"])
    // Drawn only where the widget is Wide: nothing at 1×1.
    let wideOnly = SizeProbe { $0 == .wide ? Text("12:00") : nil }
    #expect(widget(.grid([.small, .wide]), sample: wideOnly).sampleProblems() == ["clock.face draws nothing at 1×1"])
    #expect(widget(.notchRow, sample: wideOnly).sampleProblems() == ["clock.face draws nothing in the notch row"])
  }

  /// `sampleProblems` shows the sample as Home's editor does, in a window that is open: a sample that calls a client
  /// as it appears there, as a widget's view may once the window opens, fails the feature's test, as every client does
  /// when it is called in a test.
  @Test
  func aSampleIsCheckedInAWindowThatIsOpen() {
    let widget = HomeWidget(
      id: "clock.face", feature: "clock", title: "Clock", place: .grid([.small]), view: EmptyView(), sample: WindowOpenProbe()
    )
    var problems = ["not checked"]
    withKnownIssue {
      problems = widget.sampleProblems()
    } matching: { issue in
      issue.comments.contains("a client was called")
    }
    #expect(problems.isEmpty)
  }

  /// Draws a time and, as it appears in a window that is open, calls a client, which fails the test. `onAppear`, not
  /// `.task`: before macOS 26.4 SwiftUI starts a task only after the check.
  struct WindowOpenProbe: View {
    @Environment(\.isWindowOpen) private var isWindowOpen

    var body: some View {
      Text("12:00").onAppear {
        if isWindowOpen { Issue.record("a client was called") }
      }
    }
  }

  /// Draws what `content` gives for the size it is laid out at.
  struct SizeProbe: View {
    let content: (HomeWidgetSize?) -> Text?
    @Environment(\.homeWidgetSize) private var size

    var body: some View {
      content(size)
    }
  }
}
