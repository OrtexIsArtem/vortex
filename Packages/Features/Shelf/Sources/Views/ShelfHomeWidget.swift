import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// The shelf on Home: its files as small tiles to drag out, and a place to drop more.
struct ShelfHomeWidget: View {
  let store: StoreOf<ShelfFeature>
  @Environment(\.homeWidgetSize) private var size
  @State private var isTargeted = false
  /// How far the selection ring of a tile reaches beyond it.
  private static let ringRoom: CGFloat = 3

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      WidgetHeader(count: store.items.count)

      ScrollView {
        TimelineView(.everyMinute) { timeline in
          LazyVGrid(columns: Self.columns(size), spacing: 10) {
            ForEach(store.items) { item in
              ShelfTile(
                item: item,
                info: store.info[item.id],
                isSelected: store.selection.contains(item.id),
                isFresh: store.fresh.contains(item.id),
                isUnavailable: store.unavailable.contains(item.id),
                now: timeline.date,
                isCompact: true,
                dragItems: { store.state.dragItems(startingAt: item.id) }
              ) { action in
                store.send(action, animation: .snappy(duration: 0.25))
              }
            }
            DropTile(isTargeted: isTargeted, height: 72)
          }
          // The ring of a selected tile sits 3 pt outside it and a scroll view clips what lies outside: the grid
          // gets that room here and the scroll view takes it back below, so the tiles stay where they are.
          .padding([.top, .horizontal], Self.ringRoom)
        }
      }
      .scrollIndicators(.never)
      .padding([.top, .horizontal], -Self.ringRoom)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .dropTarget(isTargeted: $isTargeted) { items in
      store.send(.dropped(items), animation: .snappy(duration: 0.25))
    }
    // As in the tab: missing files are marked once Home shows, and Quick Look closes when it hides.
    .modifier(ShelfVisibilityTracking(store: store))
  }

  /// Three tiles across a large or a medium widget, both two cells wide, six across a wide one; a large one shows more
  /// rows.
  static func columns(_ size: HomeWidgetSize?) -> [GridItem] {
    Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: size == .wide ? 6 : 3)
  }
}

/// The widget with sample things on the shelf, for Home's editor: files, a text and a link drawn as the shelf's tiles
/// draw them, where Quick Look has no picture yet, in the app's language. Never the person's shelf; nothing in it answers
/// the pointer.
struct ShelfHomeWidgetSample: View {
  @Environment(\.homeWidgetSize) private var size

  /// A thing on the sample shelf: the name under its tile and what its preview shows.
  private enum Thing {
    case file(String)
    case text(String)
    case link(String)
  }

  var body: some View {
    let things = Self.things
    VStack(alignment: .leading, spacing: 10) {
      WidgetHeader(count: things.count)
      LazyVGrid(columns: ShelfHomeWidget.columns(size), spacing: 10) {
        ForEach(Array(things.enumerated()), id: \.offset) { _, thing in
          VStack(alignment: .leading, spacing: 0) {
            switch thing {
            case let .file(name):
              ShelfTile.extensionLabel((name as NSString).pathExtension).tilePreview(isCompact: true)
              ShelfTile.title(name, isCompact: true)
            case let .text(text):
              ShelfTile.textPreview(text).tilePreview(isCompact: true)
              ShelfTile.title(ShelfTile.firstLine(of: text), isCompact: true)
            case let .link(site):
              ShelfTile.linkPreview(site).tilePreview(isCompact: true)
              ShelfTile.title(site, isCompact: true)
            }
          }
        }
        DropTile(isTargeted: false, height: 72)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }

  /// Newest first: a report, a note, an app's build, a link and a screenshot.
  private static var things: [Thing] {
    [
      .file(String(localized: "Q3 report.pdf", bundle: .module)),
      .text(String(localized: "Ideas for the weekend:\n– the farmers' market\n– a bike ride along the river\n– call grandma", bundle: .module)),
      .file("app-release.aab"),
      .link("developer.apple.com"),
      .file(String(localized: "Screenshot 2026-12-11 at 14.03.12.png", bundle: .module)),
    ]
  }
}

/// The widget's first line: "Shelf" and how many things are on it, while there are any.
private struct WidgetHeader: View {
  let count: Int

  var body: some View {
    HStack(spacing: 6) {
      Text("Shelf", bundle: .module)
      if count > 0 {
        Text(count, format: .number)
          .foregroundStyle(VortexColor.tertiaryText)
      }
    }
    .font(.system(size: 12).monospacedDigit())
    .foregroundStyle(VortexColor.secondaryText)
    .frame(height: 18)
  }
}
