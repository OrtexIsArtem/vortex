import VortexCore

/// Home's first layouts: where a new user's Home puts the widgets of the features they chose in the onboarding.
///
/// - `defaultHomeLayout` is every Mac's; `countryHomeLayouts` holds one for each country that needs its own, by the code
///   macOS's region gives it ("UA"). The shell finds the Mac's country as the onboarding's Features page does: by macOS's
///   region, else by the Mac's time zone, among the countries features are made for (`FeatureModule.country`).
/// - A country's layout is only for a first run, whose onboarding offers the country's features. Any other launch
///   without Home's layout, as an update from a release that kept none, gets the default: Home as it was.
/// - A layout names the widget in the row next to the notch, and where each widget goes on Home's 4×2 grid: its id
///   (`<feature id>.<name>`), a size it offers, and its top left cell, columns 0–3 from the left and rows 0–1 from the
///   top.
/// - A widget whose feature doesn't run leaves its cells empty, and takes them once its feature starts, until the user
///   changes Home. A running feature a layout doesn't name stays off Home until the user adds it there.
/// - Home lays itself out by the layout the shell tells once, while it has none saved: a Home already laid out never
///   changes by it.
/// - HomeLayoutsTests (Shell/Tests) checks every layout: its widgets exist and offer its sizes, they stay inside the grid
///   and apart, the notch row holds a widget of the notch row, and its country is one a feature is made for.
///
/// To add a country, add its layout under its code; a feature must be made for that country. A feature removed from the
/// build takes its widgets out of these layouts.
extension FeatureRegistry {
  /// Every Mac's first layout, but in a country below: the timer in the notch row, Clipboard's history and the shelf
  /// side by side, Large 2×2 each.
  public static let defaultHomeLayout = HomeFirstLayout(
    notchRow: "timer.timer",
    grid: [
      .init(id: "clipboard.history", size: .large, column: 0, row: 0),
      .init(id: "shelf.files", size: .large, column: 2, row: 0),
    ]
  )

  /// The first layout of a Mac in each of these countries, by the country's code.
  public static let countryHomeLayouts: [String: HomeFirstLayout] = [
    // Ukraine: the timer in the notch row; Air Alerts' map and Power Outages' spiral on top, Clipboard's history and the
    // shelf under them, Medium 2×1 each.
    "UA": HomeFirstLayout(
      notchRow: "timer.timer",
      grid: [
        .init(id: "airalerts.map", size: .medium, column: 0, row: 0),
        .init(id: "outages.spiral", size: .medium, column: 2, row: 0),
        .init(id: "clipboard.history", size: .medium, column: 0, row: 1),
        .init(id: "shelf.files", size: .medium, column: 2, row: 1),
      ]
    ),
  ]
}
