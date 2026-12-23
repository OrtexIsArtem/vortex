import ComposableArchitecture
import SwiftUI
import VortexCore

/// Agents in Settings › Features: Claude Code, and which finished tasks the notch tells of.
struct AgentsSettingsView: View {
  let store: StoreOf<AgentsFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ConnectView(store: store)
        .padding(.vertical, 14)
      Hairline()
      SettingsRow(title: Text("Finished tasks", bundle: .module)) {
        Picker(selection: Binding(get: { store.settings.finishedTasks }, set: { store.send(.finishedTasksChosen($0)) })) {
          ForEach(AgentsSettings.FinishedTasks.allCases, id: \.self) { tasks in
            tasks.title.tag(tasks)
          }
        } label: {
          Text("Finished tasks", bundle: .module)
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
      }
      Text("The Claude app shows notifications of its own for the same questions. You can turn them off in its settings.", bundle: .module)
        .font(.system(size: 11.5))
        .foregroundStyle(VortexColor.tertiaryText)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 12)
    }
  }
}

extension AgentsSettings.FinishedTasks {
  fileprivate var title: Text {
    switch self {
    case .overAMinute: Text("Over a minute", bundle: .module)
    case .all: Text("All", bundle: .module)
    case .none: Text("None", bundle: .module)
    }
  }
}
