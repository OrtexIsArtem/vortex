import ComposableArchitecture
import SwiftUI
import VortexCore

/// The search for the person's place, an oblast, a raion or a hromada, by its Ukrainian or English name, each with the
/// places above it under it, Kharkiv and Zaporizhzhia with the raion and oblast they lie in. The search starts empty each
/// time it opens, and finds a name in any case, with any of ʼ ' ’ and with or without a final «ь», as
/// `RegionTree.places(matching:)` tells: first the places where it starts a word; then the oblasts and raions, never a
/// hromada, where it does less the vowels it ends in, or where the adjective does that the tree names a city with,
/// «м. Чернівці та Чернівецька територіальна громада». So a city's name finds the oblast and the raion named after it,
/// in both languages, whenever the tree names the city so or the name less its vowels starts theirs: "poltava"
/// «Полтавська область», «чернівці» «Чернівецька область», "kremenchuk" «Кременчуцький район». Then the places it is
/// inside; each oblasts, then raions, then hromadas, in Ukrainian order. English names are the source's, or else the
/// official 2010 transliteration.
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
              store.send(.areaChosen(region.id))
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
      if region.id == store.settings.area {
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
