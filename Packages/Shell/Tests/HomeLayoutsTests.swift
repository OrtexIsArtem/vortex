import ComposableArchitecture
import FeatureRegistry
import Foundation
import Testing
import VortexCore

@testable import VortexShell

// Home lays itself out by a first layout (`HomeLayout.first`), read here with the shipped layouts and the shipped
// features' widgets; a build without Home, as any feature can be removed, leaves those checks out.
#if canImport(FeatureHome)
  @testable import FeatureHome
#endif

/// Home's first layouts, Features/Registry's HomeLayouts.swift: the default and one per country where needed. Each names
/// only widgets the shipped features offer, at sizes they offer, inside the grid and apart, and a widget of the notch row
/// in the notch row. On a first run a Mac gets its country's, found as the onboarding's Features page finds it, else
/// the default, and the launch tells Home that one before any feature starts.
@MainActor
struct HomeLayoutsTests {
  /// Every layout of the file, named for the messages: the default, then each country's by its code.
  var layouts: [(name: String, layout: HomeFirstLayout)] {
    [("default", FeatureRegistry.defaultHomeLayout)]
      + FeatureRegistry.countryHomeLayouts.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
  }

  /// Where each of the shipped features' widgets goes, by its id.
  var places: [String: HomeWidgetPlace] {
    var places: [String: HomeWidgetPlace] = [:]
    for widget in FeatureRegistry.all.flatMap({ $0.makeHomeWidgets() }) {
      places[widget.id] = widget.place
    }
    return places
  }

  /// The widgets a layout names: the notch row's, then those on the grid.
  func ids(_ layout: HomeFirstLayout) -> [String] {
    [layout.notchRow].compactMap { $0 } + layout.grid.map(\.id)
  }

  // MARK: - The file

  /// A layout names only widgets the shipped features offer, each once.
  @Test
  func everyLayoutNamesWidgetsTheShippedFeaturesOffer() {
    let places = places
    for (name, layout) in layouts {
      for id in ids(layout) {
        #expect(places[id] != nil, "\(name): no shipped feature offers \(id)")
      }
      #expect(Set(ids(layout)).count == ids(layout).count, "\(name) names a widget twice")
    }
  }

  /// A widget on the grid is one of the grid, at a size it offers.
  @Test
  func everyWidgetOnTheGridTakesASizeItOffers() {
    let places = places
    for (name, layout) in layouts {
      for widget in layout.grid {
        guard let place = places[widget.id] else { continue }
        guard case let .grid(sizes) = place else {
          Issue.record("\(name): \(widget.id) is a widget of the notch row, not of the grid")
          continue
        }
        #expect(sizes.contains(widget.size), "\(name): \(widget.id) doesn't offer \(widget.size.label)")
      }
    }
  }

  /// Every widget on the grid stays inside its 4×2 cells, and no two share a cell.
  @Test
  func everyLayoutKeepsItsWidgetsInsideTheGridAndApart() {
    for (name, layout) in layouts {
      var taken: Set<[Int]> = []
      for widget in layout.grid {
        let columns = widget.column..<widget.column + widget.size.columns
        let rows = widget.row..<widget.row + widget.size.rows
        #expect(
          columns.lowerBound >= 0 && rows.lowerBound >= 0
            && columns.upperBound <= HomeGrid.columns && rows.upperBound <= HomeGrid.rows,
          "\(name): \(widget.id) leaves the grid"
        )
        for column in columns {
          for row in rows {
            #expect(taken.insert([column, row]).inserted, "\(name): \(widget.id) overlaps another widget at (\(column),\(row))")
          }
        }
      }
    }
  }

  /// The notch row holds a widget of the notch row.
  @Test
  func theNotchRowHoldsAWidgetOfTheNotchRow() {
    let places = places
    for (name, layout) in layouts {
      guard let id = layout.notchRow, let place = places[id] else { continue }
      #expect(place == .notchRow, "\(name): \(id) is a widget of the grid, not of the notch row")
    }
  }

  /// A country's layout is for a country some shipped feature is made for: the shell places the Mac only in one of
  /// those, so a layout for any other would never show.
  @Test
  func everyCountrysLayoutIsForACountryAFeatureIsMadeFor() {
    let countries = Set(FeatureRegistry.all.compactMap { $0.country?.code })
    for code in FeatureRegistry.countryHomeLayouts.keys {
      #expect(countries.contains(code), "\(code): no shipped feature is made for it")
    }
  }

  // MARK: - The one a Mac gets

  /// The first layout the shell picks at launch on a Mac with this region and time zone, from the shipped features and
  /// layouts. By default a fresh install's launch, its features not chosen yet, as `ShellSettings.prepareLaunch` leaves
  /// them.
  func homeLayout(
    _ locale: Locale,
    _ timeZone: TimeZone,
    isFreshInstall: Bool = true,
    featuresChosen: Bool = false
  ) -> HomeFirstLayout {
    var settings = ShellSettings()
    settings.featuresChosen = featuresChosen
    return ShellFeature.State(
      settings: settings,
      features: FeatureRegistry.all.map { $0.descriptor },
      isFreshInstall: isFreshInstall,
      locale: locale,
      timeZone: timeZone,
      defaultHomeLayout: FeatureRegistry.defaultHomeLayout,
      countryHomeLayouts: FeatureRegistry.countryHomeLayouts
    ).homeLayout
  }

  /// A country's layout is for a first run, whose onboarding offers the country's features: a fresh install, its
  /// features chosen at launch too (QA's `--qa-features`), or a later launch whose features aren't chosen yet, as after
  /// a quit on the onboarding's first pages.
  @Test
  func aCountrysLayoutIsForAFirstRun() throws {
    let ukraine = try #require(FeatureRegistry.countryHomeLayouts["UA"])
    #expect(homeLayout(.ukUA, .kyiv, isFreshInstall: true, featuresChosen: false) == ukraine)
    #expect(homeLayout(.ukUA, .kyiv, isFreshInstall: true, featuresChosen: true) == ukraine)
    #expect(homeLayout(.ukUA, .kyiv, isFreshInstall: false, featuresChosen: false) == ukraine)
  }

  /// Any other launch gets the default, Home as it was, wherever the Mac is: an update from 0.1.x, which kept no Home
  /// layout, so Home lays itself out by the one the shell tells, with Air Alerts and Power Outages not added.
  @Test
  func anUpdateGetsTheDefaultLayoutInUkraineToo() {
    #expect(homeLayout(.ukUA, .kyiv, isFreshInstall: false, featuresChosen: true) == FeatureRegistry.defaultHomeLayout)
    #expect(homeLayout(.enUS, .kyiv, isFreshInstall: false, featuresChosen: true) == FeatureRegistry.defaultHomeLayout)
  }

  /// A Mac in Ukraine by macOS's region, in any language and whatever its time zone, or by its time zone, the old name
  /// too, whatever its region, gets Ukraine's layout.
  @Test
  func aMacInUkraineByRegionOrTimeZoneGetsUkrainesLayout() throws {
    let ukraine = try #require(FeatureRegistry.countryHomeLayouts["UA"])
    #expect(ukraine != FeatureRegistry.defaultHomeLayout)
    #expect(homeLayout(.ukUA, .newYork) == ukraine)
    #expect(homeLayout(.enUA, .newYork) == ukraine)
    #expect(homeLayout(.enUS, .kyiv) == ukraine)
    #expect(homeLayout(.enUS, .kiev) == ukraine)
  }

  /// Any other Mac gets the default.
  @Test
  func anyOtherMacGetsTheDefault() throws {
    #expect(homeLayout(.enUS, .newYork) == FeatureRegistry.defaultHomeLayout)
    let warsaw = try #require(TimeZone(identifier: "Europe/Warsaw"))
    #expect(homeLayout(Locale(identifier: "pl_PL"), warsaw) == FeatureRegistry.defaultHomeLayout)
  }

  /// The launch tells Home the first layout for this Mac before any feature starts, so Home has it when the first
  /// widgets come.
  @Test
  func theLaunchTellsHomeItsFirstLayoutBeforeAnyFeatureStarts() async {
    let shell = ShellFeatureTests()
    let layout = HomeFirstLayout(notchRow: "timer.timer")
    let store = shell.makeStore(features: [.home, .timer], homeLayout: layout) { $0.addedFeatures = ["home", "timer"] }
    let starts = LockIsolated<[String]>([])
    store.dependencies.featuresClient.setEnabled = { [starts] id, _ in
      @SharedReader(.homeFirstLayout) var first
      starts.withValue { $0.append("\(id): \(first.notchRow ?? "none")") }
    }
    await shell.launch(store)
    await store.finish()
    #expect(starts.value == ["home: timer.timer", "timer: timer.timer"])
    @SharedReader(.homeFirstLayout) var first
    #expect(first == layout)
  }

  // MARK: - Home by them

  #if canImport(FeatureHome)
    /// Every widget the shipped features offer, all of them running.
    var everyWidget: Set<String> { Set(places.keys) }

    /// Anywhere else Home is as it was: the timer in the row next to the notch, Clipboard's history and the shelf side by
    /// side, 2×2 each.
    @Test
    func elsewhereHomeIsAsItWas() {
      let home = HomeLayout.first(FeatureRegistry.defaultHomeLayout, available: everyWidget)
      #expect(home.notchRowWidget(everyWidget) == "timer.timer")
      #expect(home.visible(everyWidget) == [
        Placement(widget: "clipboard.history", size: .large, column: 0, row: 0),
        Placement(widget: "shelf.files", size: .large, column: 2, row: 0),
      ])
    }

    /// In Ukraine, everything checked, Home is the owner's own: the timer in the notch row; the alerts' map and the
    /// outages' spiral on top, Clipboard's history and the shelf under them, Medium each. With Air Alerts unchecked, the
    /// same with the top left cell empty.
    @Test
    func inUkraineHomeIsTheOwnersOwn() throws {
      let ukraine = try #require(FeatureRegistry.countryHomeLayouts["UA"])
      let grid = [
        Placement(widget: "airalerts.map", size: .medium, column: 0, row: 0),
        Placement(widget: "outages.spiral", size: .medium, column: 2, row: 0),
        Placement(widget: "clipboard.history", size: .medium, column: 0, row: 1),
        Placement(widget: "shelf.files", size: .medium, column: 2, row: 1),
      ]
      let everything = HomeLayout.first(ukraine, available: everyWidget)
      #expect(everything.notchRowWidget(everyWidget) == "timer.timer")
      #expect(everything.visible(everyWidget) == grid)
      let noAlerts = everyWidget.filter { !$0.hasPrefix("airalerts.") }
      let withoutAlerts = HomeLayout.first(ukraine, available: noAlerts)
      #expect(withoutAlerts.notchRowWidget(noAlerts) == "timer.timer")
      #expect(withoutAlerts.visible(noAlerts) == Array(grid.dropFirst()))
    }
  #endif
}
