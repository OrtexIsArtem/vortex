import ComposableArchitecture
import SwiftUI
import VortexCore

/// Air Alerts in Settings › Features: the person's area, the notch and notifications, the city names on the map, and
/// where the data comes from.
struct AirAlertsSettingsView: View {
  let store: StoreOf<AirAlertsFeature>
  @State private var isPicking = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SettingsRow(title: Text("Area", bundle: .module), caption: hromadaCaption) {
        Button {
          isPicking = true
        } label: {
          Text("Choose", bundle: .module)
        }
        .buttonStyle(.quietCapsule)
        .disabled(store.regions == nil)
        .popover(isPresented: $isPicking, arrowEdge: .bottom) {
          PlacePicker(store: store) { isPicking = false }
        }
      }

      SettingsRow(
        title: Text("In the notch", bundle: .module),
        caption: Text("Shows an alert over your area next to the notch, and how long it has run.", bundle: .module),
        isOn: Binding(get: { store.settings.showsInNotch }, set: { store.send(.notchSwitched($0)) })
      )

      SettingsRow(
        title: Text("Notifications", bundle: .module),
        caption: Text("When an alert over your area starts, and when it ends.", bundle: .module),
        isOn: Binding(get: { store.settings.notifies }, set: { store.send(.notificationsSwitched($0)) })
      )

      if store.settings.notifies {
        PermissionRows(
          AirAlertsModule.permissionNeeds,
          statuses: store.permissionStatuses,
          turnOn: { store.send(.turnOnTapped($0)) },
          restart: { store.send(.restartTapped) }
        )
      }

      SettingsRow(
        title: Text("City names on the map", bundle: .module),
        caption: Text("Kyiv and the oblast centres, on the map in the tab and in the Map widget at 4×2.", bundle: .module),
        isOn: Binding(get: { store.settings.showsCityNames }, set: { store.send(.cityNamesSwitched($0)) })
      )

      SettingsRow(
        title: Text("Alerts", bundle: .module),
        caption: Text("The official Ukraine Alarm data, through siren.pp.ua.", bundle: .module)
      ) {
        openButton(AirAlertsFeature.sirenURL)
      }

      SettingsRow(
        title: Text("Map", bundle: .module),
        caption: Text("COD-AB Ukraine by Kartographia and OCHA, CC BY 3.0 IGO.", bundle: .module)
      ) {
        openButton(AirAlertsFeature.mapDataURL)
      }
    }
    .toggleStyle(.vortex)
    .onAppear { store.send(.settingsShown) }
    .showsAlerts(store)
  }

  private var hromadaCaption: Text {
    if let hromada = store.hromada {
      Text(verbatim: hromada.shownName)
    } else if store.hromadaIsGone {
      Text("The list of regions no longer has your area. Choose it again.", bundle: .module)
    } else {
      Text("Not chosen yet", bundle: .module)
    }
  }

  private func openButton(_ url: URL) -> some View {
    Button {
      store.send(.linkTapped(url))
    } label: {
      Text("Open", bundle: .module)
    }
    .buttonStyle(.quietCapsule)
    .help(Text(verbatim: url.absoluteString))
  }
}
