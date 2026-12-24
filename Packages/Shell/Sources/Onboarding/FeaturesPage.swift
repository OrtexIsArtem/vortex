import ComposableArchitecture
import SwiftUI
import VortexCore

/// The onboarding's Features page, right after Welcome, in groups: the features made for this Mac's country, those for a
/// program it has, the ones for everyone, then those for a program it doesn't have, and the utilities. The list scrolls;
/// the footer stays, with how many are chosen and what Vortex asks for next.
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
          if let country = store.macCountry { group(Text(country.label), store.countryFeatures) }
          companionGroups(isFound: true)
          group(Text("For everyone", bundle: .module), store.choosableFeatures)
          companionGroups(isFound: false)
          group(Text("Utilities", bundle: .module), store.choosableUtilities)
        }
      }
      Hairline()
      footer
        .frame(height: 72)
    }
    .padding(.horizontal, 40)
  }

  private func companionGroups(isFound: Bool) -> some View {
    ForEach(store.state.companionGroups(isFound: isFound), id: \.first?.id) { features in
      if let companion = features.first?.companion { group(Text(companion.label), features) }
    }
  }

  /// A group's header and its rows; nothing without any.
  @ViewBuilder
  private func group(_ title: Text, _ features: [FeatureDescriptor]) -> some View {
    if !features.isEmpty {
      title
        .font(.system(size: 12))
        .foregroundStyle(VortexColor.secondaryText)
        .accessibilityAddTraits(.isHeader)
        .padding(.top, 20)
      VStack(spacing: 0) {
        ForEach(features) { feature in
          FeatureChoiceRow(feature: feature, isChosen: store.chosen.contains(feature.id)) {
            store.send(.featureToggled(feature.id))
          }
        }
      }
      .padding(.top, 2)
    }
  }

  private var footer: some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 2) {
        Text("\(store.chosen.count) of \(store.choosable.count) features chosen", bundle: .module)
          .foregroundStyle(VortexColor.secondaryText)
        if let next {
          next
            .foregroundStyle(VortexColor.tertiaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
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

  /// What comes next: Vortex adds itself to the program that checked features work with, which may have been checked by it,
  /// and asks for permissions; nil without either.
  private var next: Text? {
    guard let program = store.connects?.name else {
      return asks.isEmpty ? nil : Text("Next, Vortex asks for: \(asks)", bundle: .module)
    }
    return asks.isEmpty
      ? Text("Next, Vortex adds itself to \(program)", bundle: .module)
      : Text("Next, Vortex adds itself to \(program) and asks for: \(asks)", bundle: .module)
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
            if feature.isRecommended {
              Text("Recommended", bundle: .module)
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

  private var needs: [String] {
    feature.choiceNeeds.map { String(localized: $0) }
  }
}
