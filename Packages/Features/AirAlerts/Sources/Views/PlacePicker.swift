import ComposableArchitecture
import SwiftUI
import VortexCore

/// The search for the person's place, an oblast, a raion or a hromada, by its Ukrainian or English name, each with the
/// places above it under it.
struct PlacePicker: View {
  let store: StoreOf<AirAlertsFeature>
  /// Once a place is chosen, so the popover closes.
  let chosen: () -> Void
  @FocusState private var isFocused: Bool

  var body: some View {
    // One search per drawing: `results` searches anew at each read.
    let results = store.results
    VStack(spacing: 0) {
      TextField(text: Binding(get: { store.query }, set: { store.send(.queryChanged($0)) })) {
        Text("Oblast, raion or hromada", bundle: .module)
      }
      .textFieldStyle(.plain)
      .font(.system(size: 13))
      .padding(.horizontal, 12)
      .frame(height: 34)
      .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(VortexColor.raised))
      .focused($isFocused)
      .padding(12)
      Hairline()
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(results) { region in
            Button {
              store.send(.hromadaChosen(region.id))
              chosen()
            } label: {
              row(region)
            }
            .buttonStyle(.plain)
          }
          if results.isEmpty {
            Text("Nothing found", bundle: .module)
              .font(.system(size: 12.5))
              .foregroundStyle(VortexColor.tertiaryText)
              .padding(12)
          }
        }
      }
    }
    .frame(width: 340, height: 380)
    .background(VortexColor.windowBackground)
    .onAppear { isFocused = true }
    .onDisappear { store.send(.pickerClosed) }
  }

  private func row(_ region: Region) -> some View {
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: region.shownName)
          .font(.system(size: 12.5))
          .lineLimit(2)
        if let parents = store.regions?.shownParents(of: region.id) {
          Text(verbatim: parents)
            .font(.system(size: 11))
            .foregroundStyle(VortexColor.tertiaryText)
            .lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      if region.id == store.settings.hromada {
        Image(systemName: "checkmark")
          .font(.system(size: 11, weight: .semibold))
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    .contentShape(Rectangle())
  }
}
