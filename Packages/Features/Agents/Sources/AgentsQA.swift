#if DEBUG
  import Foundation
  import VortexCore
  import VortexPlatform

  extension AgentsModule {
    private static var isRegistered = false

    /// QA mode's `agents` command, which stands for Claude Code's chats: `heard=<event> chat=<id>` is an event of a chat,
    /// with what it brings (`AgentsQA.event`). What comes to the notch is the shell's `card` command and `cards` section.
    static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "agents") { AgentsQA.State(store.state) }
      QA.register(command: "agents") { arguments in
        store.send(.heard(try AgentsQA.event(arguments, in: store.state)))
      }
    }
  }

  @MainActor
  enum AgentsQA {
    /// The chat as the last event left it, or a new one in the Claude app, changed by `name=`, `folder=`,
    /// `home=claude|none|<bundle id>:<name>` and `old=true`, a terminal without the mod; then what happens:
    /// - `opened`, `named`, `wrote`, `began`, `stopped`, `goesOn`, `asleep`, `closed`;
    /// - `ended [text=] [recap=] [agents=<still running>] [question= [answers=a|b] [number=] [blocking=true]]`;
    /// - `waits prompt=command|file|page|tool|plan|question|form|signIn|other [text=] [reason=] [count=]`;
    /// - `failed failure=overloaded|signIn|payment|limit|other`.
    static func event(_ arguments: [String: String], in state: AgentsFeature.State) throws -> ChatEvent {
      guard let id = arguments["chat"], !id.isEmpty else { throw QAError("agents heard=<event> takes chat=<id>") }
      var chat = state.chats[id: id]?.chat ?? Chat(id: id, folder: "vortex", home: .claudeApp, hasMod: true)
      if let name = arguments["name"] { chat.name = name.isEmpty ? nil : name }
      if let folder = arguments["folder"] { chat.folder = folder }
      if let home = arguments["home"] { chat.home = self.home(home) }
      if let old = arguments["old"] { chat.hasMod = old != "true" }
      return ChatEvent(chat: chat, kind: try kind(arguments))
    }

    private static func home(_ argument: String) -> Chat.Home {
      if argument == "claude" { return .claudeApp }
      let parts = argument.split(separator: ":", maxSplits: 1).map(String.init)
      return .app(argument == "none" ? nil : AppInfo(bundleID: parts[0], name: parts.last ?? argument))
    }

    private static func kind(_ arguments: [String: String]) throws -> ChatEvent.Kind {
      switch arguments["heard"] {
      case "opened": return .opened
      case "named": return .named
      case "wrote": return .wrote
      case "began": return .began
      case "stopped": return .ended(TurnEnd(isAnswer: false, text: "", runningAgents: 0))
      case "ended":
        let question = arguments["question"].map { title in
          Question(
            number: Int(arguments["number"] ?? "") ?? 1,
            title: title,
            answers: arguments["answers"]?.split(separator: "|").map(String.init) ?? [],
            isBlocking: arguments["blocking"] == "true"
          )
        }
        return .ended(
          TurnEnd(
            isAnswer: true, question: question, recap: arguments["recap"], text: arguments["text"] ?? "",
            runningAgents: Int(arguments["agents"] ?? "") ?? 0
          )
        )
      case "waits": return .waits(try prompt(arguments))
      case "goesOn": return .goesOn
      case "failed":
        let failures: [String: Failure] = [
          "overloaded": .overloaded, "signIn": .signIn, "payment": .payment, "limit": .limit, "other": .other,
        ]
        guard let failure = failures[arguments["failure"] ?? ""] else {
          throw QAError("failed takes failure=\(failures.keys.sorted().joined(separator: "|"))")
        }
        return .failed(failure)
      case "asleep": return .asleep
      case "closed": return .closed
      default:
        throw QAError("agents takes heard=opened|named|wrote|began|ended|stopped|waits|goesOn|failed|asleep|closed")
      }
    }

    private static func prompt(_ arguments: [String: String]) throws -> Prompt {
      let text = arguments["text"] ?? ""
      switch arguments["prompt"] {
      case "command": return .command(text, reason: arguments["reason"])
      case "file": return .file(text)
      case "page": return .page(text)
      case "tool": return .tool(text)
      case "plan": return .plan(text)
      case "question": return .question(text, count: Int(arguments["count"] ?? "") ?? 1)
      case "form": return .form(server: text, message: arguments["reason"], isSignIn: false)
      case "signIn": return .form(server: text, message: arguments["reason"], isSignIn: true)
      case "other": return .other
      default: throw QAError("waits takes prompt=command|file|page|tool|plan|question|form|signIn|other")
      }
    }

    /// Agents in the state dump.
    struct State: Encodable {
      /// Each chat, in the order they were first heard.
      var chats: [Chat]

      struct Chat: Encodable {
        var id: String
        var name: String?
        /// Its cards at the notch, by id.
        var cards: [String]
      }

      init(_ state: AgentsFeature.State) {
        let cards = state.entry?.cards ?? []
        chats = state.chats.map { chat in
          Chat(id: chat.id, name: chat.chat.name, cards: cards.map(\.id).filter { FeatureAgents.Chat.id(ofCard: $0) == chat.id })
        }
      }
    }
  }
#endif
