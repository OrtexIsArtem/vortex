import ComposableArchitecture
import SwiftUI
import VortexCore

/// The onboarding's Features page, right after Welcome: on a Mac in a country some features are made for, those first
/// under its label and the others under "For everyone"; elsewhere the features without a header; then the utilities as
/// a group of their own. The list scrolls; the footer stays, with how many are chosen and what Vortex asks for next.
struct FeaturesPage: View {
  let store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      FittingPage {
        VStack(alignment: .leading, spacing: 0) {
          Text("Choose your features", bundle: .module)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(VortexColor.primaryText)
            .padding(.top, 52)
          Text("Recommended ones are already on. You can add or remove any of them later in Features.", bundle: .module)
            .font(.system(size: 13))
            .foregroundStyle(VortexColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
          let countryFeatures = store.countryFeatures
          if let country = store.macCountry, !countryFeatures.isEmpty {
            group(Text(country.label), countryFeatures, top: 18)
            if !store.choosableFeatures.isEmpty {
              group(Text("For everyone", bundle: .module), store.choosableFeatures)
            }
          } else {
            VStack(spacing: 0) {
              rows(store.choosableFeatures)
            }
            .padding(.top, 18)
          }
          let utilities = store.choosableUtilities
          if !utilities.isEmpty {
            group(Text("Utilities", bundle: .module), utilities)
          }
        }
      }
      Hairline()
      footer
        .frame(height: 72)
    }
    .padding(.horizontal, 40)
  }

  /// A group's header, `top` under what comes before, and its rows.
  @ViewBuilder
  private func group(_ title: Text, _ features: [FeatureDescriptor], top: CGFloat = 22) -> some View {
    title
      .font(.system(size: 12))
      .foregroundStyle(VortexColor.secondaryText)
      .accessibilityAddTraits(.isHeader)
      .padding(.top, top)
    VStack(spacing: 0) {
      rows(features)
    }
    .padding(.top, 2)
  }

  private func rows(_ features: [FeatureDescriptor]) -> some View {
    ForEach(features) { feature in
      FeatureChoiceRow(
        feature: feature,
        companion: store.companions[feature.id] == nil ? nil : feature.companion,
        isChosen: store.chosen.contains(feature.id)
      ) {
        store.send(.featureToggled(feature.id))
      }
    }
  }

  private var footer: some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 2) {
        Text("\(store.chosen.count) of \(store.choosable.count) features chosen", bundle: .module)
          .foregroundStyle(VortexColor.secondaryText)
        Text("Next, Vortex asks for: \(asks)", bundle: .module)
          .foregroundStyle(VortexColor.tertiaryText)
      }
      .font(.system(size: 11.5))
      .frame(maxWidth: .infinity, alignment: .leading)
      Button {
        store.send(.nextTapped)
      } label: {
        Text("Next", bundle: .module)
      }
      .buttonStyle(PrimaryCapsuleButtonStyle(height: 36, fontSize: 13))
      .keyboardShortcut(.defaultAction)
      .disabled(!store.buttons.nextEnabled)
    }
  }

  /// The permissions the next pages ask for, from what the chosen features and utilities need.
  private var asks: String {
    store.catalog.asked
      .filter { store.statuses[$0.permission] != .notNeeded }
      .map { String(localized: $0.permission.title) }
      .formatted(.list(type: .and, width: .narrow))
  }
}

/// A feature to check or uncheck: its box, symbol, name and line, and what it needs (`choiceNeeds`).
private struct FeatureChoiceRow: View {
  let feature: FeatureDescriptor
  /// The program it works with, if this Mac has it.
  let companion: Companion?
  let isChosen: Bool
  let toggle: () -> Void

  var body: some View {
    Button(action: toggle) {
      HStack(spacing: 14) {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .fill(isChosen ? VortexColor.accent : .clear)
          .strokeBorder(isChosen ? .clear : VortexColor.track, lineWidth: 1.5)
          .frame(width: 20, height: 20)
          .overlay {
            if isChosen {
              Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(VortexColor.onAccent)
            }
          }
        Image(systemName: feature.symbol)
          .font(.system(size: 16))
          .foregroundStyle(VortexColor.primaryText)
          .frame(width: 34, height: 34)
          .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(VortexColor.raised))
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 7) {
            Text(feature.title)
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(VortexColor.primaryText)
            if let tag {
              tag
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(VortexColor.secondaryText)
                .padding(.horizontal, 6)
                .frame(height: 17)
                .overlay(Capsule().strokeBorder(VortexColor.track))
            }
          }
          // A line too long for the row wraps rather than being cut; the row grows for it.
          Text(feature.summary)
            .font(.system(size: 12))
            .foregroundStyle(VortexColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !needs.isEmpty {
          Text(needs.formatted(.list(type: .and, width: .narrow)))
            .font(.system(size: 11))
            .foregroundStyle(VortexColor.tertiaryText)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 132, alignment: .trailing)
        }
      }
      .padding(.vertical, 10)
      .frame(minHeight: 66)
      .contentShape(Rectangle())
      .overlay(alignment: .bottom) { Hairline() }
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isChosen ? [.isSelected] : [])
  }

  /// Why it is offered here, in a word beside its name.
  private var tag: Text? {
    if let companion { return Text(companion.label) }
    return feature.isRecommended ? Text("Recommended", bundle: .module) : nil
  }

  private var needs: [String] {
    feature.choiceNeeds.map { String(localized: $0) }
  }
}
