import ComposableArchitecture
import SwiftUI
import VortexCore

/// Power Outages in Settings › Features: the region, its operator and the queue, and the warnings before an outage, in
/// the notch and as a notification, both off at first.
struct OutagesSettingsView: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SettingsRow(
        title: Text("Region", bundle: .module),
        caption: Text("Only regions with a schedule Vortex can read are listed.", bundle: .module)
      ) {
        RegionPicker(store: store)
          .fixedSize()
      }
      if let region = store.region, region.operators.count > 1 {
        SettingsRow(title: Text("Operator", bundle: .module)) {
          OperatorPicker(store: store)
            .fixedSize()
        }
      }
      if store.chosenOperator != nil {
        SettingsRow(
          title: Text("Queue", bundle: .module),
          caption: Text("Its menu opens the operator's page, which finds your queue by your address.", bundle: .module)
        ) {
          QueueMenu(store: store)
        }
      }
      SettingsRow(
        title: Text("Show in the notch", bundle: .module),
        caption: Text("While the schedule says the power is off, until when. The notch flashes 10 minutes before an outage.", bundle: .module),
        isOn: Binding(get: { store.settings.showsInNotch }, set: { store.send(.notchToggled($0)) })
      )
      SettingsRow(
        title: Text("Notify before an outage", bundle: .module),
        caption: Text("10 minutes before the power goes off, by the schedule.", bundle: .module),
        isOn: Binding(get: { store.settings.notifies }, set: { store.send(.notificationsToggled($0)) })
      )
      // The permission is needed only while notifications are on.
      if store.settings.notifies {
        PermissionRows(
          OutagesModule.permissionNeeds,
          statuses: store.permissionStatuses,
          turnOn: { store.send(.turnOnTapped($0)) },
          restart: { store.send(.restartTapped) }
        )
      }
    }
    .toggleStyle(.vortex)
    .onAppear { store.send(.settingsShown) }
  }
}
