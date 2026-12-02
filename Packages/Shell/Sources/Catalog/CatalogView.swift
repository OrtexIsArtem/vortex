import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// The catalog: every feature Vortex ships but the built-in ones, those added and those you can add, then the utilities
/// in a section of their own, in the large window. A card or a utility's row opens its page; a row's switch adds or
/// removes the utility.
struct CatalogView: View {
  let store: StoreOf<ShellFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Features", bundle: .module)
        .font(.system(size: 13, weight: .semibold))
        .frame(height: VortexMetrics.headerHeight)
        .padding(.leading, 10)

      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Text(
            "Everything is built into Vortex. Add what you need, remove what you don't. Vortex goes online only for features you add that say so, only to the hosts they list, and through commands you allow in Keys.",
            bundle: .module
          )
            .font(.system(size: 12.5))
            .foregroundStyle(VortexColor.tertiaryText)

          if store.isSafeMode {
            SafeModeBanner(store: store, showsCatalogButton: false)
          }

          let added = store.catalogAdded
          if !added.isEmpty {
            section(Text("Added", bundle: .module), count: added.count, features: added, isAdded: true)
          }
          let available = store.catalogAvailable
          if available.isEmpty {
            Text("Everything is added", bundle: .module)
              .font(.system(size: 12))
              .foregroundStyle(VortexColor.tertiaryText)
          } else {
            section(Text("Can add", bundle: .module), count: available.count, features: available, isAdded: false)
          }
          let utilities = store.catalogUtilities
          if !utilities.isEmpty {
            utilitySection(utilities)
          }
        }
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .padding(.bottom, 18)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func section(_ title: Text, count: Int, features: [FeatureDescriptor], isAdded: Bool) -> some View {
    let rows = features.map { ($0, store.state.catalogBadges(for: $0)) }
    // Cards in a section share one height: taller when one of them has badges, and taller still when its badges take
    // more lines.
    let height: CGFloat = rows.contains { !$0.1.isEmpty } ? 104 : 84
    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 6) {
        title.foregroundStyle(VortexColor.secondaryText)
        Text(verbatim: "\(count)").monospacedDigit().foregroundStyle(VortexColor.tertiaryText)
      }
      .font(.system(size: 12))
      CardGrid(minHeight: height) {
        ForEach(rows, id: \.0.id) { feature, badges in
          CatalogCard(
            feature: feature,
            badges: badges,
            warning: isAdded ? store.state.permissionOff(for: feature) : nil,
            start: startAction(for: feature, isAdded: isAdded)
          ) {
            store.send(.tabSelected(.catalogPage(feature.id)))
          }
        }
      }
    }
  }

  /// "Utilities": a compact row for each, added or not, in one card; the switch at the end of a row adds or removes it.
  private func utilitySection(_ utilities: [FeatureDescriptor]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 6) {
        Text("Utilities", bundle: .module).foregroundStyle(VortexColor.secondaryText)
        Text(verbatim: "\(utilities.count)").monospacedDigit().foregroundStyle(VortexColor.tertiaryText)
      }
      .font(.system(size: 12))
      VStack(spacing: 0) {
        ForEach(Array(utilities.enumerated()), id: \.element.id) { index, utility in
          let isAdded = store.state.isAdded(utility)
          UtilityRow(
            feature: utility,
            badges: store.state.catalogBadges(for: utility),
            warning: isAdded ? store.state.permissionOff(for: utility) : nil,
            isAdded: isAdded,
            switchable: utility.suspension == nil,
            switched: { store.send(.utilitySwitched(utility.id, isOn: $0)) },
            open: { store.send(.tabSelected(.catalogPage(utility.id))) }
          )
          if index < utilities.count - 1 {
            Hairline().padding(.leading, 56)
          }
        }
      }
      .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(VortexColor.card))
      // A row's hover fill stays inside the card's corners.
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(VortexColor.cardEdge))
    }
  }

  /// In safe mode an added feature that waits starts from its card.
  private func startAction(for feature: FeatureDescriptor, isAdded: Bool) -> (() -> Void)? {
    guard isAdded, store.isSafeMode, feature.suspension == nil, !store.settings.stoppedFeatures.contains(feature.id),
          !store.runningFeatures.contains(where: { $0.id == feature.id })
    else { return nil }
    return { store.send(.startFeatureTapped(feature.id)) }
  }
}

/// The cards of a section, three to a row, all as tall as the tallest of them needs and at least `minHeight`: a
/// section's cards share one height, however many lines a card's badges take.
private struct CardGrid: Layout {
  let minHeight: CGFloat
  private let columns = 3
  private let spacing: CGFloat = 10

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 0
    let rows = (subviews.count + columns - 1) / columns
    let height = cardHeight(subviews, width: width)
    return CGSize(width: width, height: CGFloat(rows) * height + CGFloat(max(rows - 1, 0)) * spacing)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let size = CGSize(width: columnWidth(bounds.width), height: cardHeight(subviews, width: bounds.width))
    for (index, card) in subviews.enumerated() {
      let x = bounds.minX + CGFloat(index % columns) * (size.width + spacing)
      let y = bounds.minY + CGFloat(index / columns) * (size.height + spacing)
      card.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
    }
  }

  private func columnWidth(_ width: CGFloat) -> CGFloat {
    (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
  }

  private func cardHeight(_ cards: Subviews, width: CGFloat) -> CGFloat {
    let proposal = ProposedViewSize(width: columnWidth(width), height: nil)
    return cards.reduce(minHeight) { max($0, $1.sizeThatFits(proposal).height) }
  }
}

#if DEBUG
  #Preview("A feature that goes online, for one country, in Can add") {
    CatalogView(store: Store(initialState: ShellFeature.State(features: [.onlinePreview])) { ShellFeature() })
      .frame(width: 824, height: 388)
  }
#endif
