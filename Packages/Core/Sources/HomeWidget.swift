import AppKit
import ComposableArchitecture
import SwiftUI

/// The sizes a widget takes on Home's grid of 4×2 cells. The grid is the same on every Mac, a wider window on a wide
/// notch leaving margins at its sides, so the sizes are exact points, as for widgets on an iPhone.
public enum HomeWidgetSize: String, CaseIterable, Codable, Sendable {
  /// 1×1, 143×182.
  case small
  /// 2×1, 298×182.
  case medium
  /// 4×1, 608×182.
  case wide
  /// 2×2, 298×376.
  case large
  /// 4×2, 608×376: the whole grid.
  case full

  public var columns: Int {
    switch self {
    case .small: 1
    case .medium, .large: 2
    case .wide, .full: 4
    }
  }

  public var rows: Int {
    switch self {
    case .small, .medium, .wide: 1
    case .large, .full: 2
    }
  }

  /// The widget's size on screen, its cells and the gaps between them.
  public var points: CGSize {
    CGSize(
      width: CGFloat(columns) * HomeGrid.cell.width + CGFloat(columns - 1) * HomeGrid.gap,
      height: CGFloat(rows) * HomeGrid.cell.height + CGFloat(rows - 1) * HomeGrid.gap
    )
  }

  /// "2×1": columns by rows.
  public var label: String { "\(columns)×\(rows)" }
}

/// The grid under Home's notch row: 4×2 cells of 143×182 pt, 12 pt apart, 8 pt from the sides and 12 pt from the
/// bottom of the window.
public enum HomeGrid {
  public static let columns = 4
  public static let rows = 2
  public static let cell = CGSize(width: 143, height: 182)
  public static let gap: CGFloat = 12
  public static let sideInset: CGFloat = 8
  public static let bottomInset: CGFloat = 12

  /// Where a widget of `size` whose top left cell is `column`, `row` sits, in the area under the notch row: the tab's
  /// own width, the sidebar not counted.
  public static func frame(column: Int, row: Int, size: HomeWidgetSize) -> CGRect {
    CGRect(
      origin: CGPoint(x: sideInset + CGFloat(column) * (cell.width + gap), y: CGFloat(row) * (cell.height + gap)),
      size: size.points
    )
  }
}

/// Where a widget goes on Home: the row next to the notch, or the grid in one of its sizes, in order of preference.
public enum HomeWidgetPlace: Equatable, Sendable {
  case notchRow
  case grid([HomeWidgetSize])
}

/// One of a feature's widgets on Home. A feature offers one or two (`FeatureModule.makeHomeWidgets()`); the shell
/// collects them from running features and hands them to Home in `homeWidgets`, and Home never knows the features
/// themselves. The view reads its size from `homeWidgetSize`.
public struct HomeWidget: Identifiable {
  /// `<feature id>.<name>`, which Home keeps in its layout.
  public let id: String
  public let feature: FeatureID
  /// The widget's name in the editor, such as "History".
  public let title: LocalizedStringResource
  public let place: HomeWidgetPlace
  /// A click on the widget's own spots, outside Home's editor, opens its feature's tab: for a widget with nothing to
  /// click in it, as Air Alerts' and Power Outages' are. Off by default: a widget without it does nothing on a click.
  /// Its controls keep their clicks either way.
  public let opensTab: Bool
  public let view: AnyView
  /// The widget drawn from sample data, which Home's editor shows in its panel and in the copy where Add would put it,
  /// so a widget that is empty until it is set up still shows what it does; nil shows `view` there. It reads its size
  /// from `homeWidgetSize`, as `view` does.
  ///
  /// A sample shows no personal data. It may read only data that ships with the app, as Air Alerts' map sample reads
  /// the bundled map from its feature's store; it calls no client and sends nothing. `sampleProblems()` proves that it
  /// draws at each size, and that no client is called while it draws or in its `onAppear`.
  public let sample: AnyView?
  /// The feature's name and symbol for the editor; the shell fills them from the feature's description.
  public var featureTitle: LocalizedStringResource
  public var featureSymbol: String

  @MainActor
  public init(
    id: String,
    feature: FeatureID,
    title: LocalizedStringResource,
    place: HomeWidgetPlace,
    opensTab: Bool = false,
    view: some View,
    sample: (any View)? = nil
  ) {
    self.id = id
    self.feature = feature
    self.title = title
    self.place = place
    self.opensTab = opensTab
    self.view = AnyView(view)
    self.sample = sample.map { AnyView($0) }
    featureTitle = title
    featureSymbol = "square.grid.2x2"
  }

  /// What's wrong with a feature's widgets, empty when nothing is: at most two widgets, ids `<feature>.<name>` and
  /// each once, 1–3 different grid sizes.
  public static func problems(_ widgets: [HomeWidget], feature: FeatureID) -> [String] {
    var problems: [String] = []
    if widgets.count > 2 { problems.append("\(feature) offers \(widgets.count) widgets; at most 2") }
    var ids: Set<String> = []
    for widget in widgets {
      if !widget.id.hasPrefix("\(feature).") || widget.id.count <= feature.count + 1 {
        problems.append("\(widget.id) doesn't start with \(feature).")
      }
      if !ids.insert(widget.id).inserted { problems.append("\(widget.id) is there twice") }
      if case let .grid(sizes) = widget.place {
        if !(1...3).contains(sizes.count) { problems.append("\(widget.id) has \(sizes.count) sizes; 1–3") }
        if Set(sizes).count != sizes.count { problems.append("\(widget.id) names a size twice") }
      }
    }
    return problems
  }

  /// What's wrong with the widget's sample, empty when nothing is: there is none, or it draws nothing at a size the
  /// widget offers, or in the notch row. For a feature's test: it shows the sample as Home's editor does, in a window
  /// that is open, at each size; as it appears there it runs its `onAppear`, and in a test every client fails the test
  /// when it is called. So it proves the sample draws at each size, and no client is called while it draws or in its
  /// `onAppear`. SwiftUI may start a `.task` only after the check, as before macOS 26.4, so the check can't vouch for one.
  @MainActor
  public func sampleProblems() -> [String] {
    guard let sample else { return ["\(id) has no sample"] }
    let sizes: [HomeWidgetSize?] = if case let .grid(sizes) = place { sizes } else { [nil] }
    return sizes.compactMap { size in
      // The notch row spans Home's column on a notch of the usual width.
      let room = size?.points
        ?? CGSize(width: WindowSize.regular.size.width - VortexMetrics.sidebarWidth, height: VortexMetrics.headerHeight)
      let shown = sample.environment(\.homeWidgetSize, size).environment(\.isWindowOpen, true)
      guard Self.drawn(shown, in: room)?.hasInk != true else { return nil }
      return "\(id) draws nothing " + (size.map { "at \($0.label)" } ?? "in the notch row")
    }
  }

  /// What `content` draws at `room` in a window off every display. Laying it out there makes it appear, which runs its
  /// `onAppear` before it is drawn.
  @MainActor
  private static func drawn(_ content: some View, in room: CGSize) -> CGImage? {
    let window = NSWindow(
      contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: room),
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    let host = NSHostingView(rootView: content.frame(width: room.width, height: room.height))
    window.contentView = host
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    host.layoutSubtreeIfNeeded()
    guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
    host.cacheDisplay(in: host.bounds, to: image)
    return image.cgImage
  }
}

extension CGImage {
  /// Some pixel isn't transparent: in the premultiplied pixels a renderer makes, a clear one is all zeros.
  fileprivate var hasInk: Bool {
    guard let data = dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return false }
    return (0..<CFDataGetLength(data)).contains { bytes[$0] != 0 }
  }
}

extension EnvironmentValues {
  /// Widgets of the running features, in sidebar order, for Home.
  @Entry public var homeWidgets: [HomeWidget] = []
  /// The size Home lays this widget out at; nil in the row next to the notch.
  @Entry public var homeWidgetSize: HomeWidgetSize? = nil
}

/// A widget as the shell tells it to Home, without its view: what Home's layout and editor need, names in the app's
/// language.
public struct HomeWidgetInfo: Equatable, Sendable {
  public var id: String
  public var feature: FeatureID
  public var place: HomeWidgetPlace
  public var name: String
  public var featureName: String
  public var featureSymbol: String

  public init(
    id: String,
    feature: FeatureID,
    place: HomeWidgetPlace,
    name: String,
    featureName: String,
    featureSymbol: String
  ) {
    self.id = id
    self.feature = feature
    self.place = place
    self.name = name
    self.featureName = featureName
    self.featureSymbol = featureSymbol
  }
}

extension SharedReaderKey where Self == InMemoryKey<[HomeWidgetInfo]?>.Default {
  /// The running features' widgets, in sidebar order; nil until the shell first tells them, once every feature has
  /// started at launch. Only the shell writes it, then whenever the running features or their order change; Home follows
  /// it whether its tab shows or not.
  public static var runningHomeWidgets: Self {
    Self[.inMemory("runningHomeWidgets"), default: nil]
  }
}

extension SharedReaderKey where Self == InMemoryKey<[FeatureID]>.Default {
  /// Features whose page asked for their first widget on Home ("Add to Home"). The shell adds a request; Home takes it
  /// away once it has put the widget on Home or found no room.
  public static var homeAddRequests: Self {
    Self[.inMemory("homeAddRequests"), default: []]
  }
}

extension SharedReaderKey where Self == InMemoryKey<Set<FeatureID>>.Default {
  /// The features with a widget on Home now. Only Home writes it; a feature's page says "On Home" by it.
  public static var featuresOnHome: Self {
    Self[.inMemory("featuresOnHome"), default: []]
  }

  /// The features whose "Add to Home" found no room: their page says so under its buttons. Home puts a feature in as
  /// it takes a request without room, and takes it out once a widget of the feature is on Home or its first widget
  /// would fit; the shell empties it whenever the window's tab changes, so it speaks only for the page in view.
  public static var noRoomOnHome: Self {
    Self[.inMemory("noRoomOnHome"), default: []]
  }
}
