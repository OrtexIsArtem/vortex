import ComposableArchitecture
import Foundation
import SwiftUI
import Testing
import VortexCore

@testable import FeatureClipboard

/// Home's rows: at most 10 pinned items, then the newest unpinned ones, 20 rows in all.
extension ClipboardFeatureTests {
  /// A history of `pinned` pinned items and `copies` other ones, each newest first.
  func homeState(pinned: Int, copies: Int) -> ClipboardFeature.State {
    var state = ClipboardFeature.State()
    let newest = now.value
    state.items = history(
      (0..<pinned).map { item("pinned \($0)", id: 1_000 + $0, copiedAt: newest - Double($0), isPinned: true) }
        + (0..<copies).map { item("copy \($0)", id: 2_000 + $0, copiedAt: newest - Double($0)) }
    )
    return state
  }

  func texts(_ prefix: String, _ count: Int) -> [ClipboardItem.Content] {
    (0..<count).map { .text("\(prefix) \($0)") }
  }

  @Test
  func homeShowsTheNewestTenPinnedItemsThenTheNewestCopies() {
    let state = homeState(pinned: 25, copies: 30)
    #expect(state.homeItems.map(\.content) == texts("pinned", 10) + texts("copy", 10))
    // The tab still shows every pin.
    #expect(state.shownItems.filter(\.isPinned).count == 25)
    #expect(homeState(pinned: 3, copies: 100).homeItems.map(\.content) == texts("pinned", 3) + texts("copy", 17))
  }

  @Test
  func pinsPastTheTenthStayOffHomeEvenWithRoom() {
    let state = homeState(pinned: 15, copies: 3)
    #expect(state.homeItems.map(\.content) == texts("pinned", 10) + texts("copy", 3))
    #expect(state.shownItems.filter(\.isPinned).count == 15)
  }

  @Test
  func withoutPinsHomeShowsTheNewestTwenty() {
    #expect(homeState(pinned: 0, copies: 30).homeItems.map(\.content) == texts("copy", 20))
    #expect(homeState(pinned: 0, copies: 5).homeItems.map(\.content) == texts("copy", 5))
    #expect(homeState(pinned: 0, copies: 0).homeItems.isEmpty)
  }

  /// While the history is empty, the widget on Home says so and how to fill it: under its name, «Nothing copied yet» and
  /// a line saying that what is copied shows here, which may wrap, so three lines of text or more. Once anything is
  /// copied, its row takes their place: the name and one row, two lines.
  @MainActor
  @Test
  func anEmptyHistorySaysOnHomeHowToFillIt() async throws {
    func widget(copies: Int) -> ClipboardHomeWidget {
      ClipboardHomeWidget(store: Store(initialState: homeState(pinned: 0, copies: copies)) { EmptyReducer() })
    }
    #expect(try await linesOfText(in: widget(copies: 0), at: .medium) >= 3)
    #expect(try await linesOfText(in: widget(copies: 1), at: .medium) == 2)
  }

  /// How many lines of text `view` draws at `size` as Home lays it out on its card, drawn in a window off the screen:
  /// the bands of pixel rows with ink, top to bottom, which blank rows keep apart.
  @MainActor
  func linesOfText(in view: some View, at size: HomeWidgetSize) async throws -> Int {
    let room = CGRect(x: 0, y: 0, width: size.points.width - 32, height: size.points.height - 28)
    let window = NSWindow(
      contentRect: room.offsetBy(dx: -20_000, dy: -20_000), styleMask: .borderless, backing: .buffered, defer: false
    )
    let host = NSHostingView(rootView: view.environment(\.homeWidgetSize, size).frame(width: room.width, height: room.height))
    window.contentView = host
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    let start = ContinuousClock.now
    var lines = 0
    while lines == 0, ContinuousClock.now - start < .seconds(2) {
      try await Task.sleep(for: .milliseconds(20))
      let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: picture)
      let inked = (0..<picture.pixelsHigh).map { row in
        (0..<picture.pixelsWide).contains { (picture.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0 }
      }
      lines = zip([false] + inked, inked).count { wasInked, isInked in isInked && !wasInked }
    }
    return lines
  }
}
