import ComposableArchitecture

/// Home's first layout: where a new user's Home puts the widgets of the features they chose. The app holds one for every
/// Mac and one for each country that needs its own (Features/Registry); the shell tells Home the one for this Mac in
/// `homeFirstLayout`, and Home lays itself out by it once.
public struct HomeFirstLayout: Equatable, Sendable {
  /// The widget in the row next to the notch; nil leaves the row to Home's title.
  public var notchRow: String?
  /// The widgets on the grid.
  public var grid: [Widget]

  public init(notchRow: String? = nil, grid: [Widget] = []) {
    self.notchRow = notchRow
    self.grid = grid
  }

  /// A widget on the grid: its id, a size it offers, and its top left cell, columns 0–3 from the left and rows 0–1 from
  /// the top.
  public struct Widget: Equatable, Sendable {
    public var id: String
    public var size: HomeWidgetSize
    public var column: Int
    public var row: Int

    public init(id: String, size: HomeWidgetSize, column: Int, row: Int) {
      self.id = id
      self.size = size
      self.column = column
      self.row = row
    }
  }
}

extension SharedReaderKey where Self == InMemoryKey<HomeFirstLayout>.Default {
  /// Home's first layout on this Mac: its country's, else the default. Only the shell writes it, at launch before any
  /// feature starts; Home lays itself out by it once the first widgets come.
  public static var homeFirstLayout: Self {
    Self[.inMemory("homeFirstLayout"), default: HomeFirstLayout()]
  }
}
