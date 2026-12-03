import ComposableArchitecture
import SwiftUI
import VortexCore

/// The person's hromada on Home: the alert icon, its name, and its status with how long it has run.
struct HromadaWidget: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Air Alerts", bundle: .module)
        .font(.system(size: 12))
        .foregroundStyle(VortexColor.secondaryText)
      if let hromada = store.hromada, let status = store.hromadaStatus {
        HromadaStatusView(name: hromada.shownName, status: status, reading: store.reading, now: store.now, isStacked: size == .small)
      } else {
        Text("Choose your hromada in the Air Alerts tab.", bundle: .module)
          .font(.system(size: 12))
          .foregroundStyle(VortexColor.tertiaryText)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .showsAlerts(store)
  }
}

/// The map on Home, oblast borders only; Wide has the hromada's status beside it, Full the raions and the city names too.
struct MapWidget: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Text("Air Alerts", bundle: .module)
        Spacer(minLength: 0)
        switch store.snapshot == nil ? .noData : store.reading {
        case .live: EmptyView()
        case .delayed: Text("Delayed", bundle: .module)
        case .noData: Text("No data", bundle: .module)
        }
      }
      .font(.system(size: 12))
      .foregroundStyle(VortexColor.secondaryText)
      HStack(alignment: .top, spacing: 16) {
        if let map = store.map {
          AlertMapView(
            map: map,
            areas: store.areas,
            ownOblast: store.ownOblast,
            showsRaions: size == .full,
            showsCityNames: size == .full && store.settings.showsCityNames,
            thinLines: true,
            background: VortexColor.dock
          )
        }
        if size == .wide, let hromada = store.hromada, let status = store.hromadaStatus {
          HromadaStatusView(name: hromada.shownName, status: status, reading: store.reading, now: store.now)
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

/// The hromada's icon, name and status, with its other alerts under them: the tab's card and the widgets'.
struct HromadaStatusView: View {
  let name: String
  let status: PlaceStatus
  let reading: Freshness.Reading
  let now: Date
  /// The icon over the texts and the name in two lines, without the other alerts, for a Small widget; beside them, in
  /// three lines and with them elsewhere.
  var isStacked = false

  var body: some View {
    let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
    layout {
      AlertIcon(state: status.air, size: isStacked ? 30 : 32)
      VStack(alignment: .leading, spacing: 3) {
        Text(verbatim: name)
          .font(.system(size: 12.5, weight: .medium))
          .lineLimit(isStacked ? 2 : 3)
        // «Повітряна тривога» is a little wider than Small: one line, so the level and its duration fit under it.
        status.title
          .font(.system(size: 13, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.85)
        status.detail(reading: reading, now: now)?
          .font(.system(size: 11.5))
          .foregroundStyle(VortexColor.secondaryText)
        // Small has no room for them under the level and its duration: three lines in uk while Delayed.
        if !isStacked, let first = status.others.first {
          status.others.dropFirst().reduce(first.label) { $0 + Text(verbatim: " · ") + $1.label }
            .font(.system(size: 11))
            .foregroundStyle(VortexColor.tertiaryText)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    }
  }
}
