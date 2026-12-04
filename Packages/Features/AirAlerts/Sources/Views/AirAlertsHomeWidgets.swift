import ComposableArchitecture
import SwiftUI
import VortexCore

/// The person's area on Home: the alert icon, its name, and its status with how long it has run.
struct AreaWidget: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      WidgetHeader(store: store, saysAgeOnly: true)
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
      WidgetHeader(store: store, saysAgeOnly: size == .wide && store.area != nil)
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

/// Both widgets' first line: "Air Alerts", and on its right how fresh the alerts are while they aren't live. Over the map
/// alone it says "No data" before any, "Delayed" under 2 min old, then "Updated 5 min ago", Delayed or No data; over the
/// area's status (Your area, and the map at Wide with an area), which says the rest, only that age, from 2 min. Small's
/// title fills its line, and a line more would push its status out: there the age takes the title's place. It ticks
/// every second while the window is open, as the tab's source line does.
private struct WidgetHeader: View {
  let store: StoreOf<AirAlertsFeature>
  /// Only the age, from 2 min: over the area's status, which already says Delayed or No data.
  var saysAgeOnly = false
  @Environment(\.homeWidgetSize) private var size
  @Environment(\.isWindowOpen) private var isWindowOpen

  var body: some View {
    Group {
      if isWindowOpen {
        TimelineView(.periodic(from: .now, by: 1)) { context in
          line(at: context.date)
        }
      } else {
        line(at: store.now)
      }
    }
    .font(.system(size: 12))
    .foregroundStyle(VortexColor.secondaryText)
    // Never squeezed by the status under it, which gives up its own lines instead.
    .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder
  private func line(at now: Date) -> some View {
    let label = Freshness.label(store.reading, updatedAt: store.updatedAt, now: now)
    if size == .small {
      Group {
        if case let .updated(age) = label {
          Text("Updated \(age.ageText) ago", bundle: .module)
        } else {
          Text("Air Alerts", bundle: .module)
        }
      }
      // «Оновлено 23 год тому» is a little wider than Small.
      .lineLimit(1)
      .minimumScaleFactor(0.7)
    } else {
      HStack(spacing: 6) {
        Text("Air Alerts", bundle: .module)
        Spacer(minLength: 0)
        switch label {
        case let .updated(age): Text("Updated \(age.ageText) ago", bundle: .module)
        case .delayed where !saysAgeOnly: Text("Delayed", bundle: .module)
        case .noData where !saysAgeOnly: Text("No data", bundle: .module)
        default: EmptyView()
        }
      }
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
