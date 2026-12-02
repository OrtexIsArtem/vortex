import ComposableArchitecture
import SwiftUI
import VortexCore

// The region, operator and queue menus of the tab and the settings, which size them.

/// The region, in the names' alphabetical order. Until one is chosen, or after a saved one leaves the list, it asks for
/// one.
struct RegionPicker: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    Picker(selection: Binding(get: { store.region?.id }, set: { if let id = $0 { store.send(.regionChosen(id)) } })) {
      if store.region == nil {
        Text("Choose a region", bundle: .module).tag(String?.none)
      }
      ForEach(regions) { region in
        Text(region.name).tag(Optional(region.id))
      }
    } label: {
      Text("Region", bundle: .module)
    }
    .labelsHidden()
  }

  private var regions: [Region] {
    Region.all.sorted { String(localized: $0.name).localizedStandardCompare(String(localized: $1.name)) == .orderedAscending }
  }
}

/// The region's operator, where it has more than one.
struct OperatorPicker: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    if let region = store.region, region.operators.count > 1 {
      Picker(selection: Binding(get: { store.chosenOperator?.id }, set: { if let id = $0 { store.send(.operatorChosen(id)) } })) {
        if store.chosenOperator == nil {
          Text("Choose an operator", bundle: .module).tag(String?.none)
        }
        ForEach(region.operators) { chosen in
          Text(chosen.name).tag(Optional(chosen.id))
        }
      } label: {
        Text("Operator", bundle: .module)
      }
      .labelsHidden()
    }
  }
}

/// The queue, as the operator numbers its queues, and at the menu's end the operator's page that finds it by address.
/// A saved queue the operator no longer has isn't offered.
struct QueueMenu: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    if let chosenOperator = store.chosenOperator {
      let queue = store.queue
      Menu {
        Picker(selection: Binding(get: { queue }, set: { if let queue = $0 { store.send(.queueChosen(queue)) } })) {
          ForEach(chosenOperator.queues.queues, id: \.self) { queue in
            Text(chosenOperator.queues.name(queue)).tag(Optional(queue))
          }
        } label: {
          Text("Queue", bundle: .module)
        }
        .pickerStyle(.inline)
        .labelsHidden()
        Divider()
        Button {
          store.send(.linkTapped(chosenOperator.queueLookup))
        } label: {
          Text("Find Your Queue by Address…", bundle: .module)
        }
      } label: {
        if let queue {
          Text(chosenOperator.queues.name(queue))
        } else {
          Text("Choose a queue", bundle: .module)
        }
      }
      .fixedSize()
    }
  }
}

/// The operator's page that finds one's queue by address, in the browser.
struct QueueLookupButton: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    Button {
      if let page = store.chosenOperator?.queueLookup { store.send(.linkTapped(page)) }
    } label: {
      HStack(spacing: 4) {
        Text("Find your queue", bundle: .module)
        Image(systemName: "arrow.up.right")
          .font(.system(size: 9, weight: .semibold))
      }
    }
    .buttonStyle(.quietCapsule)
    .help(Text("Opens the operator's page, which finds your queue by your address", bundle: .module))
  }
}
