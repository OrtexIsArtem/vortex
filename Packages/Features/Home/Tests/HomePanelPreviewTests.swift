import AppKit
import SwiftUI
import Testing
import VortexCore

@testable import FeatureHome

/// The editor panel's preview of a widget lays it out at its real size before scaling it down to the panel. The panel
/// and the copy of a widget where Add would put it show the widget's sample when it has one, and the widget itself
/// otherwise; Home shows the widget itself.
@MainActor
struct HomePanelPreviewTests {
  /// The width a widget's view was laid out at.
  @MainActor
  final class Width {
    var value: CGFloat = 0
  }

  /// The names of the views that appeared, in order.
  @MainActor
  final class Appeared {
    var names: [String] = []
  }

  /// A notch row widget's preview is as wide as Home's notch row, so its view lays out as it does there.
  @Test
  func aNotchRowWidgetIsPreviewedAsWideAsTheRow() async throws {
    let width = Width()
    let widget = HomeWidget(
      id: "timer.timer",
      feature: "timer",
      title: "Timer",
      place: .notchRow,
      view: GeometryReader { proxy in
        Color.clear.onAppear { width.value = proxy.size.width }
      }
    )
    let window = NSWindow(
      contentRect: CGRect(x: -20_000, y: -20_000, width: 200, height: 120),
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    window.contentView = NSHostingView(rootView: WidgetThumbnail(widget: widget, size: nil))
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    let start = ContinuousClock.now
    while width.value == 0, ContinuousClock.now - start < .seconds(2) {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(width.value == HomeView.gridWidth)
  }

  /// A widget whose views say "live" or "sample" as they appear; without a sample when `hasSample` is false.
  func widget(_ place: HomeWidgetPlace, hasSample: Bool, appeared: Appeared) -> HomeWidget {
    HomeWidget(
      id: "clock.face",
      feature: "clock",
      title: "Clock",
      place: place,
      view: Color.clear.onAppear { appeared.names.append("live") },
      sample: hasSample ? Color.clear.onAppear { appeared.names.append("sample") } : nil
    )
  }

  /// Shows `view` in a window off the screen until one of the widget's views appears: the names of those that did.
  func shown(in view: some View, appeared: Appeared) async throws -> [String] {
    let window = NSWindow(
      contentRect: CGRect(x: -20_000, y: -20_000, width: 700, height: 400),
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    window.contentView = NSHostingView(rootView: view)
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    let start = ContinuousClock.now
    while appeared.names.isEmpty, ContinuousClock.now - start < .seconds(2) {
      try await Task.sleep(for: .milliseconds(20))
    }
    return appeared.names
  }

  /// The panel's preview, a grid widget's or the notch row's, and the copy where Add would put it, on the grid or in the
  /// notch row, show the sample of a widget that has one, never the widget itself: it may be empty until it is set up.
  @Test(arguments: [true, false])
  func thePanelAndTheCopyShowTheSample(hasSample: Bool) async throws {
    let expected = [hasSample ? "sample" : "live"]
    var appeared = Appeared()
    let grid = widget(.grid([.medium]), hasSample: hasSample, appeared: appeared)
    #expect(try await shown(in: WidgetThumbnail(widget: grid, size: .medium), appeared: appeared) == expected)
    appeared = Appeared()
    let row = widget(.notchRow, hasSample: hasSample, appeared: appeared)
    #expect(try await shown(in: WidgetThumbnail(widget: row, size: nil), appeared: appeared) == expected)
    appeared = Appeared()
    let copy = widget(.grid([.medium]), hasSample: hasSample, appeared: appeared)
    #expect(try await shown(in: WidgetCopy(widget: copy, size: .medium), appeared: appeared) == expected)
    appeared = Appeared()
    let rowCopy = widget(.notchRow, hasSample: hasSample, appeared: appeared)
    #expect(try await shown(in: NotchRowCopy(widget: rowCopy), appeared: appeared) == expected)
  }

  /// On Home a widget shows itself, with whatever it holds, though it has a sample.
  @Test
  func homeShowsTheWidgetItselfNotItsSample() async throws {
    let appeared = Appeared()
    let card = HomeWidgetCard(
      widget: widget(.grid([.medium]), hasSample: true, appeared: appeared),
      placement: Placement(widget: "clock.face", size: .medium, column: 0, row: 0),
      isEditing: false,
      remove: {}
    )
    #expect(try await shown(in: card, appeared: appeared) == ["live"])
  }
}
