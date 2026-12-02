import ComposableArchitecture
import SwiftUI
import VortexCore

/// Power Outages in Settings › Features: the region, its operator and the queue.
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
    }
  }
}
