import ComposableArchitecture
import SwiftUI
import VortexCore

/// The search for the person's hromada, by its Ukrainian or English name, each with its raion and oblast under it.
struct HromadaPicker: View {
  let store: StoreOf<AirAlertsFeature>
  /// Once a hromada is chosen, so the popover closes.
  let chosen: () -> Void
  @FocusState private var isFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      TextField(text: Binding(get: { store.query }, set: { store.send(.queryChanged($0)) })) {
        Text("Hromada or city", bundle: .module)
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
          ForEach(store.results) { region in
            Button {
              store.send(.hromadaChosen(region.id))
              chosen()
            } label: {
              row(region)
            }
            .buttonStyle(.plain)
          }
          if store.results.isEmpty {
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
  }

  private func row(_ region: Region) -> some View {
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: region.shownName)
          .font(.system(size: 12.5))
          .lineLimit(2)
        Text(verbatim: area(of: region))
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
          .lineLimit(1)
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

  /// Its raion and oblast: "Poltavskyi raion, Poltavska oblast".
  private func area(of region: Region) -> String {
    guard let regions = store.regions else { return "" }
    return regions.lineage(of: region.id).dropFirst().compactMap { regions.regions[$0]?.shownName }.joined(separator: ", ")
  }
}
