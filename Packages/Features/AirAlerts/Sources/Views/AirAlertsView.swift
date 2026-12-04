import ComposableArchitecture
import SwiftUI
import VortexCore

/// The Air Alerts tab: the map, the person's hromada with its status, the alerts in force, and under them where the data
/// comes from, how fresh it is, and that this isn't an official warning system.
struct AirAlertsView: View {
  let store: StoreOf<AirAlertsFeature>
  @State private var isPicking = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Air Alerts", bundle: .module)
        .font(.system(size: 13, weight: .semibold))
        .frame(height: VortexMetrics.headerHeight)
        .padding(.leading, 10)

      HStack(alignment: .top, spacing: 16) {
        Group {
          if let map = store.map {
            ZoomableAlertMap(
              map: map,
              areas: store.areas,
              ownOblast: store.ownOblast,
              showsCityNames: store.settings.showsCityNames
            )
          } else {
            Color.clear
          }
        }
        .frame(width: 380, height: 255, alignment: .topLeading)
        VStack(alignment: .leading, spacing: 14) {
          hromada
            .popover(isPresented: $isPicking, arrowEdge: .bottom) {
              PlacePicker(store: store) { isPicking = false }
            }
          alerts
        }
      }
      .padding(.leading, 10)
      .padding(.trailing, 18)

      Spacer(minLength: 10)
      AboutTheData(store: store)
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .padding(.bottom, 14)
    }
    .showsAlerts(store)
  }

  /// The person's place, the places above it and its status; a click chooses another. Before they choose, the button
  /// to.
  @ViewBuilder
  private var hromada: some View {
    if let hromada = store.hromada, let status = store.hromadaStatus {
      Button {
        isPicking = true
      } label: {
        HromadaStatusView(
          place: hromada,
          parents: store.regions?.shownParents(of: hromada.id),
          status: status,
          reading: store.reading,
          now: store.now
        )
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help(Text("Choose another area", bundle: .module))
    } else {
      Button {
        isPicking = true
      } label: {
        Text("Choose your area", bundle: .module)
      }
      .buttonStyle(.primaryCapsule)
      .disabled(store.regions == nil)
    }
  }

  /// Every alert in force, the newest first; the count leaves out the alerts of a day or more.
  private var alerts: some View {
    let list = store.reading == .noData ? [] : store.snapshot?.list(at: store.now) ?? []
    return VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        Text("Active alerts", bundle: .module)
        if !list.isEmpty, let snapshot = store.snapshot {
          Text(snapshot.count(at: store.now), format: .number)
            .foregroundStyle(VortexColor.tertiaryText)
        }
      }
      .font(.system(size: 12).monospacedDigit())
      .foregroundStyle(VortexColor.secondaryText)
      // Only live data says there are none.
      if list.isEmpty {
        Group {
          switch store.reading {
          case .live: Text("No alerts", bundle: .module)
          case .delayed: Text("Delayed", bundle: .module)
          case .noData: Text("No data", bundle: .module)
          }
        }
        .font(.system(size: 12))
        .foregroundStyle(VortexColor.tertiaryText)
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(list, id: \.self) { alert in
            AlertRow(alert: alert, name: name(of: alert.region), now: store.now)
          }
        }
      }
      .scrollIndicators(.never)
    }
  }

  private func name(of region: RegionID) -> String {
    store.regions?.regions[region]?.shownName ?? region
  }
}

/// An alert in the tab's list: its colour, where, what if not an air alert, and for how long.
private struct AlertRow: View {
  let alert: Alert
  let name: String
  let now: Date

  var body: some View {
    HStack(spacing: 8) {
      Circle()
        .fill(alert.airLevel(at: now)?.color ?? VortexColor.secondaryText)
        .frame(width: 7, height: 7)
      VStack(alignment: .leading, spacing: 1) {
        Text(verbatim: name)
          .lineLimit(1)
        if alert.kind != .air {
          alert.kind.label
            .font(.system(size: 11))
            .foregroundStyle(VortexColor.tertiaryText)
        }
      }
      Spacer(minLength: 6)
      Text(verbatim: Duration.since(alert.since, now: now).alertText)
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(VortexColor.tertiaryText)
    }
    .font(.system(size: 12))
    .frame(minHeight: 26)
  }
}

/// Under the tab: that siren.pp.ua isn't answering, or that the Mac is offline, once that lasts; the source and how
/// fresh its data is; that this isn't an official warning system; and the map's credit.
private struct AboutTheData: View {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.isWindowOpen) private var isWindowOpen
  @State private var isAddingToken = false

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      // The ages tick only while the window shows them.
      if isWindowOpen {
        TimelineView(.periodic(from: .now, by: 1)) { context in
          freshness(at: context.date)
        }
      } else {
        freshness(at: store.now)
      }
      Text("This is not an official warning system. Follow the sirens and the official Air Alert app.", bundle: .module)
      Text("Map: COD-AB Ukraine by Kartographia and OCHA, CC BY 3.0 IGO", bundle: .module)
    }
    .font(.system(size: 11))
    .foregroundStyle(VortexColor.tertiaryText)
    .lineLimit(1)
  }

  /// siren.pp.ua's silence once it has lasted 30 s, with what stands in for it, or the token's field that would let
  /// alerts.in.ua; then the source and how fresh its data is.
  private func freshness(at now: Date) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      if let silence = store.state.primarySilence(at: now) {
        HStack(spacing: 8) {
          outage(silence)
            .foregroundStyle(VortexColor.secondaryText)
          if store.outage == .addToken {
            Button {
              isAddingToken = true
            } label: {
              Text("Add a token", bundle: .module)
            }
            .buttonStyle(.quietCapsule)
            .popover(isPresented: $isAddingToken, arrowEdge: .top) {
              TokenRow(store: store)
                .padding(.horizontal, 16)
                // Room for the caption beside the field and its button, which keep their size.
                .frame(width: 560)
                // The settings' type, not the footer's small grey single line, which the popover would inherit.
                .font(.system(size: 13))
                .foregroundStyle(VortexColor.primaryText)
                .lineLimit(nil)
            }
          }
        }
      }
      source(at: now)
    }
  }

  /// "siren.pp.ua hasn't answered for 45 sec", and whether alerts.in.ua stands in, can't, or would with a token; or "No
  /// internet" alone, while the Mac is offline.
  private func outage(_ silence: Duration) -> Text {
    let silent = Text("siren.pp.ua hasn't answered for \(silence.ageText)", bundle: .module)
    let separator = Text(verbatim: " · ")
    switch store.outage {
    case .offline: return Text("No internet", bundle: .module)
    case .fallbackServes: return silent + separator + Text("data from alerts.in.ua", bundle: .module)
    case .fallbackUnavailable: return silent + separator + Text("the backup source is unavailable", bundle: .module)
    case .addToken: return silent + separator + Text("Add an alerts.in.ua token as a backup source", bundle: .module)
    case .alone: return silent
    }
  }

  /// Where the alerts shown come from, and how long ago their data was taken; with none to show, the source asked and
  /// "no data".
  private func source(at now: Date) -> Text {
    guard store.reading != .noData, store.snapshot != nil, let updatedAt = store.updatedAt else {
      return store.source == .fallback
        ? Text("Data: alerts.in.ua · no data", bundle: .module)
        : Text("Data: Ukraine Alarm via siren.pp.ua · no data", bundle: .module)
    }
    let age = Duration.since(updatedAt, now: now).ageText
    return store.shownSource == .fallback
      ? Text("Data: alerts.in.ua · updated \(age) ago", bundle: .module)
      : Text("Data: Ukraine Alarm via siren.pp.ua · updated \(age) ago", bundle: .module)
  }
}

extension View {
  /// While the window is open on it, the view tells the feature it shows the alerts: they are asked for only while
  /// something does (`AirAlertsFeature.State.isShown`).
  func showsAlerts(_ store: StoreOf<AirAlertsFeature>) -> some View {
    modifier(ShowsAlerts(store: store))
  }
}

private struct ShowsAlerts: ViewModifier {
  let store: StoreOf<AirAlertsFeature>
  @Environment(\.isWindowOpen) private var isWindowOpen

  func body(content: Content) -> some View {
    content.task(id: isWindowOpen) {
      guard isWindowOpen else { return }
      store.send(.viewShown)
      // Until the window closes or the view leaves it, either of which cancels the task.
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(60 * 60))
      }
      store.send(.viewHidden)
    }
  }
}
