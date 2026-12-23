import ComposableArchitecture
import SwiftUI
import VortexCore

/// Connecting Claude Code: the feature's one step of setup, on its page in the catalog, in the onboarding and in its
/// settings. Before, the button and what it does; after, which chats are heard already and how a question will look.
struct ConnectView: View {
  let store: StoreOf<AgentsFeature>
  @Environment(\.isWindowOpen) private var isWindowOpen

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if store.isConnected {
        connected
      } else {
        connect
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .onAppear { store.send(.connection(.shown)) }
    .onChange(of: isWindowOpen) { _, isOpen in
      if isOpen { store.send(.connection(.shown)) }
    }
  }

  @ViewBuilder
  private var connect: some View {
    let failure = store.connection.failure
    let isConnecting = store.connection.isConnecting
    if let line = failure?.line {
      Text(verbatim: line)
    }
    if failure == .notInstalled {
      Button {
        store.send(.connection(.downloadTapped))
      } label: {
        HStack(spacing: 4) {
          Text(verbatim: "claude.com/claude-code")
          Image(systemName: "arrow.up.right")
            .font(.system(size: 9, weight: .semibold))
        }
      }
      .buttonStyle(.link)
    }
    HStack(spacing: 10) {
      Button {
        store.send(.connection(.connectTapped))
      } label: {
        failure == nil ? Text("Connect Claude Code", bundle: .module) : Text("Try again", bundle: .module)
      }
      .buttonStyle(.primaryCapsule)
      .disabled(isConnecting)
      if isConnecting { ProgressView().controlSize(.small) }
    }
    caption(
      Text("Vortex adds a small plugin to Claude Code. It tells Vortex when Claude asks, finishes or nears a limit. Nothing leaves this Mac.", bundle: .module)
    )
  }

  @ViewBuilder
  private var connected: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("Connected ✓", bundle: .module)
      Self.openChats(store.open).map(caption)
    }
    Button {
      store.send(.connection(.exampleTapped))
    } label: {
      Text("Show an example", bundle: .module)
    }
    .buttonStyle(.quietCapsule)
  }

  /// Why some of the open chats aren't heard yet, nil once all are; and how many are, as soon as it is one.
  static func openChats(_ open: [OpenChat]?) -> Text? {
    guard let open, open.isEmpty || open.contains(where: \.isHeard) else {
      return Text("Open chats join after Claude restarts.", bundle: .module)
    }
    let heard = open.count(where: \.isHeard)
    return heard == open.count
      ? nil : Text("Hears \(heard) of \(open.count) open chats. The rest join after Claude restarts.", bundle: .module)
  }

  private func caption(_ text: Text) -> some View {
    text
      .font(.system(size: 11.5))
      .foregroundStyle(VortexColor.tertiaryText)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// The onboarding's page of it and the catalog's, where one may leave it for later.
struct ConnectStepView: View {
  let store: StoreOf<AgentsFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ConnectView(store: store)
      Spacer(minLength: 12)
      if !store.isConnected {
        Text("You can do this later in Settings › Features › Agents.", bundle: .module)
          .font(.system(size: 11.5))
          .foregroundStyle(VortexColor.tertiaryText)
      }
    }
  }
}
