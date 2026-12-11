import ComposableArchitecture
import SwiftUI
import VortexCore

/// Stay Awake's own settings in Settings › Features: the administrator permission lid-closed mode needs, given once,
/// and «Remove permission» while it is given, which asks macOS's prompt again.
struct KeepAwakeSettingsView: View {
  let store: StoreOf<KeepAwakeFeature>

  var body: some View {
    SettingsRow(
      title: Text("Administrator permission", bundle: .module),
      caption: store.hasRule
        ? Text("Given once for “Stay awake, lid closed”, so macOS doesn't ask again.", bundle: .module)
        : Text("macOS asks for it once, the first time you choose “Stay awake, lid closed”.", bundle: .module)
    ) {
      if store.hasRule {
        Button {
          store.send(.removeRuleTapped)
        } label: {
          Text("Remove permission", bundle: .module)
        }
        .buttonStyle(.quietCapsule)
        .disabled(store.isRemovingRule)
      }
    }
    .onAppear { store.send(.settingsShown) }
  }
}
