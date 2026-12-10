import ComposableArchitecture
import FeatureRegistry
import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// Home's first layouts, Features/Registry's HomeLayouts.swift: the default and one per country where needed. Each names
/// only widgets the shipped features offer, at sizes they offer, inside the grid and apart, and a widget of the notch row
/// in the notch row.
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
}
