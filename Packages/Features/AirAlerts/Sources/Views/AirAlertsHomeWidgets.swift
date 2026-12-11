import ComposableArchitecture
import SwiftUI
import VortexCore

/// The person's area on Home: the alert icon, its name, and its status with how long it has run.
struct AreaWidget: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      WidgetHeader(store: store, isOverStatus: true)
      if let area = store.area, let status = store.areaStatus {
        AreaStatusView(place: area, status: status, reading: store.reading, now: store.now, isStacked: size == .small)
      } else {
        Text("Choose your area in the Air Alerts tab.", bundle: .module)
          .font(.system(size: 12))
          .foregroundStyle(VortexColor.tertiaryText)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .showsAlerts(store)
  }
}

/// The map on Home, oblast borders only; Wide has the area's status beside it, Full the raions and the city names too.
struct MapWidget: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      // Wide's area status, beside the map, says Delayed or No data itself.
      WidgetHeader(store: store, isOverStatus: size == .wide && store.area != nil)
      HStack(alignment: .top, spacing: 16) {
        if let map = store.map {
          AlertMapView(
            map: map,
            areas: store.areas,
            ownOblast: store.ownOblast,
            showsRaions: size == .full,
            showsCityNames: size == .full && store.settings.showsCityNames,
            background: VortexColor.dock
          )
        }
        if size == .wide, let area = store.area, let status = store.areaStatus {
          AreaStatusView(place: area, status: status, reading: store.reading, now: store.now)
            .frame(maxWidth: 280, alignment: .leading)
          Spacer(minLength: 0)
        }
      }
      // Alone, the map is centred; the spacer after the status keeps the two at the left.
      .frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .showsAlerts(store)
  }
}

/// Both widgets' first line: "Air Alerts", and on its right how fresh the alerts are while they aren't live, as `told`
/// picks from `Freshness.label`: over the map alone "No data" before any, "Delayed" under 2 min old, then "Updated 5 min
/// ago", Delayed or No data; over the area's status (Your area, and the map at Wide with an area), which says the rest,
/// only that age, from 2 min, and on Small "Delayed" too. Small's title fills its line, and a line more would push its
/// status out: there the freshness takes the title's place. It ticks every second while the window is open, as the
/// tab's source line does.
struct WidgetHeader: View {
  let store: StoreOf<AirAlertsFeature>
  /// Over the area's status, which says Delayed and No data itself.
  var isOverStatus = false
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    Ticking(now: store.now) { now in
      let label = Freshness.label(store.reading, updatedAt: store.updatedAt, now: now)
      HeaderLine(told: Self.told(label, isOverStatus: isOverStatus, isSmall: size == .small))
    }
  }

  /// What the header tells of how fresh the data is: all of it over the map alone; over the area's status only the age,
  /// but on Small "Delayed" too, as Small's status, short of room, gives up "as last known" (`AreaStatusView`), and late
  /// data would look live.
  static func told(_ label: Freshness.Label?, isOverStatus: Bool, isSmall: Bool) -> Freshness.Label? {
    switch label {
    case .delayed? where isOverStatus && !isSmall, .noData? where isOverStatus: nil
    default: label
    }
  }

}

/// The header's line: "Air Alerts", and on its right what `told` says of how fresh the alerts are; on Small, whose title
/// fills its line, that in the title's place. The samples' header, told nothing, is the title alone.
struct HeaderLine: View {
  let told: Freshness.Label?
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    Group {
      if size == .small {
        (told.map(Self.text) ?? Text("Air Alerts", bundle: .module))
          // «Оновлено 23 год тому» is a little wider than Small.
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      } else {
        HStack(spacing: 6) {
          Text("Air Alerts", bundle: .module)
          Spacer(minLength: 0)
          if let told { Self.text(told) }
        }
      }
    }
    .font(.system(size: 12))
    .foregroundStyle(VortexColor.secondaryText)
    // Never squeezed by the status under it, which gives up its own lines instead.
    .fixedSize(horizontal: false, vertical: true)
  }

  private static func text(_ label: Freshness.Label) -> Text {
    switch label {
    case let .updated(age): Text("Updated \(age.ageText) ago", bundle: .module)
    case .delayed: Text("Delayed", bundle: .module)
    case .noData: Text("No data", bundle: .module)
    }
  }
}

/// The place's icon, name and status, with its other alerts under them: the tab's card and the widgets'. Small stacks
/// them, without the other alerts: the name whole, in up to four lines that shrink rather than break a word; the caption
/// in two lines, "Red level · as last known" while Delayed, that in the duration's place. Short of room, the caption
/// loses the duration, then goes, so the header above is never squeezed.
struct AreaStatusView: View {
  let place: Region
  /// The places above it, under its name: the tab's card, as the picker's row.
  var parents: String?
  let status: PlaceStatus
  let reading: Freshness.Reading
  let now: Date
  /// The icon over the texts, without the other alerts, for a Small widget; beside them, with them, elsewhere.
  var isStacked = false

  var body: some View {
    let details = status.details(reading: reading, now: now, isShort: isStacked)
    if isStacked {
      // Small never cuts the name nor squeezes the header above: where they leave no room, the last line gives way,
      // the duration first, then the level.
      ViewThatFits(in: .vertical) {
        ForEach(details, id: \.self) { stacked($0) }
        stacked(nil)
      }
    } else {
      HStack(alignment: .top, spacing: 10) {
        AlertIcon(state: status.air)
        texts(details.first)
      }
    }
  }

  private func stacked(_ detail: String?) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      AlertIcon(state: status.air, size: 30)
      texts(detail)
    }
  }

  private func texts(_ detail: String?) -> some View {
    let isPartial = if case .partial = status.air { true } else { false }
    return VStack(alignment: .leading, spacing: 3) {
      Text(verbatim: place.shownName)
        .font(.system(size: 12.5, weight: .medium))
        // On Small up to four lines, shrinking rather than break a word or cut the name, which fits every place of the
        // tree in either language; elsewhere three, an oblast's or a raion's long word, «Дніпропетровська», shrinking
        // a little rather than break.
        .lineLimit(isStacked ? 4 : 3)
        .minimumScaleFactor(isStacked ? 0.7 : place.kind == .hromada ? 1 : 0.85)
      if let parents {
        Text(verbatim: parents)
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
          .lineLimit(2)
      }
      // «Повітряна тривога» is a little wider than Small: one line, so the level and its duration fit under it.
      // «Тривога в частині області» takes two.
      status.title(of: place.kind)
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(isPartial ? 2 : 1)
        .minimumScaleFactor(0.85)
      // Small's two lines, «Червоний рівень · за останніми даними» while Delayed, shrink a little rather than cut it.
      if let detail {
        Text(verbatim: detail)
          .font(.system(size: 11.5))
          .foregroundStyle(VortexColor.secondaryText)
          .lineLimit(isStacked ? 2 : nil)
          .minimumScaleFactor(isStacked ? 0.85 : 1)
      }
      // Small has no room for them under the level and its duration.
      if !isStacked, let first = status.others.first {
        status.others.dropFirst().reduce(first.label) { $0 + Text(verbatim: " · ") + $1.label }
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// What the widgets' samples in Home's editor show, alike in both: Kyiv under a red air alert for 47 minutes, on a map
/// of a heavy day, the north and the east red, the centre yellow, Crimea and Luhansk oblast under alerts of a day or
/// more. Fixed: no request, no area, no settings; the samples read only the map the feature has read from its bundle.
enum WidgetSample {
  static let now = Date(timeIntervalSinceReferenceDate: 0)
  static let area = Region(id: "31", kind: .oblast, parent: nil, name: "м. Київ", englishName: Transliteration.latin("м. Київ"))
  static let status = PlaceStatus(air: .alert(.red), since: now.addingTimeInterval(-47 * 60), others: [])

  /// The oblasts under an alert, by their COD-AB P-codes, which start each of their shapes' own; the rest are calm.
  private static let oblasts: [String: AreaState] = [
    // Kyiv and its oblast, Chernihiv, Sumy, Kharkiv, Donetsk, Dnipropetrovsk, Zaporizhzhia.
    "UA80": .alert(.red), "UA32": .alert(.red), "UA74": .alert(.red), "UA59": .alert(.red),
    "UA63": .alert(.red), "UA14": .alert(.red), "UA12": .alert(.red), "UA23": .alert(.red),
    // Poltava, Cherkasy, Mykolaiv.
    "UA53": .alert(.yellow), "UA71": .alert(.yellow), "UA48": .alert(.yellow),
    // Crimea, Sevastopol, Luhansk.
    "UA01": .alert(.longRunning), "UA85": .alert(.longRunning), "UA44": .alert(.longRunning),
  ]

  /// What each of the map's shapes shows.
  static func areas(on map: UkraineMap) -> [String: AreaState] {
    Dictionary(uniqueKeysWithValues: map.shapes.map { ($0.id, oblasts[String($0.id.prefix(4))] ?? .calm) })
  }

  /// Kyiv's shape, which the map outlines in white as the area's oblast.
  static func ownOblast(on map: UkraineMap) -> Set<String> {
    Set(map.shapes.map(\.id).filter { $0.hasPrefix("UA80") })
  }
}

/// "Your area" with the sample's area and status, as `AreaWidget` draws them.
struct AreaWidgetSample: View {
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HeaderLine(told: nil)
      AreaStatusView(
        place: WidgetSample.area, status: WidgetSample.status, reading: .live, now: WidgetSample.now, isStacked: size == .small
      )
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// The map with the sample's alerts, as `MapWidget` draws it: raions and city names at Full, the area's status beside it
/// at Wide. Of the feature's store it reads only the map, which the feature reads from its bundle as it starts.
struct MapWidgetSample: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HeaderLine(told: nil)
      HStack(alignment: .top, spacing: 16) {
        if let map = store.map {
          AlertMapView(
            map: map,
            areas: WidgetSample.areas(on: map),
            ownOblast: WidgetSample.ownOblast(on: map),
            showsRaions: size == .full,
            showsCityNames: size == .full,
            background: VortexColor.dock
          )
        }
        if size == .wide {
          AreaStatusView(place: WidgetSample.area, status: WidgetSample.status, reading: .live, now: WidgetSample.now)
            .frame(maxWidth: 280, alignment: .leading)
          Spacer(minLength: 0)
        }
      }
      .frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}
