import ComposableArchitecture
import SwiftUI
import VortexCore

/// One click that connects a program to every feature that works with it, and beside each what became of it.
struct ConnectContent: View {
  let store: StoreOf<OnboardingFeature>
  let companion: Companion
  let features: [FeatureDescriptor]

  var body: some View {
    let connected = features.filter { store.stepsDone.contains($0.id) }
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 20) {
        ForEach(features) { row($0).frame(maxWidth: .infinity, alignment: .leading) }
      }
      HStack(spacing: 14) {
        if connected.count < features.count {
          Button {
            store.send(.connectTapped)
          } label: {
            Text("Connect \(companion.name)", bundle: .module)
          }
          .buttonStyle(.primaryCapsule)
          .disabled(!store.connecting.isEmpty)
          .opacity(store.connecting.isEmpty ? 1 : 0.35)
        }
        VStack(alignment: .leading, spacing: 2) {
          if connected.isEmpty {
            Text("Adds Vortex to \(companion.name)'s settings.", bundle: .module)
            Text("You can do this later in Features.", bundle: .module)
          } else {
            Text("Open chats join after Claude restarts.", bundle: .module)
          }
        }
      }
      .frame(minHeight: 32)
    }
    .font(.system(size: 11.5))
    .foregroundStyle(VortexColor.tertiaryText)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// A feature and what it brings, or why it couldn't be connected; a mark once it is.
  private func row(_ feature: FeatureDescriptor) -> some View {
    let isConnected = store.stepsDone.contains(feature.id), problem = isConnected ? nil : store.connectProblems[feature.id]
    return VStack(alignment: .leading, spacing: 3) {
      HStack(spacing: 7) {
        Image(systemName: feature.symbol)
          .font(.system(size: 12))
        Text(feature.title)
          .font(.system(size: 13, weight: .semibold))
        if isConnected {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
        } else if store.connecting.first == feature.id {
          ProgressView().controlSize(.mini)
        }
      }
      .foregroundStyle(VortexColor.primaryText)
      .frame(height: 16)
      (problem.map { Text(verbatim: $0) } ?? Text(feature.summary))
        .foregroundStyle(problem == nil ? VortexColor.secondaryText : VortexColor.primaryText)
        // Room for two lines: a short reason in place of a longer line moves nothing under the pointer.
        .frame(minHeight: 28, alignment: .top)
    }
  }
}
