#if DEBUG
  import Foundation
  import VortexCore
  import VortexPlatform

  extension AgentsModule {
    private static var isRegistered = false

    /// QA mode's `agents` command, which stands for Claude Code and for the person:
    /// - `heard=<event> chat=<id>`: an event of a chat, with what it brings (`AgentsQA.event`);
    /// - `open=<id>:idle|working|waiting[:deaf],…|none`: what `claude` says of the open chats, `deaf` one that doesn't
    ///   talk to Vortex; `none`: no answer;
    /// - `connect=connected|notInstalled|tooOld|forbidden|failed`: how the command after Connect ends;
    /// - `press=connect|example`: the buttons of its step and its settings.
    /// What comes to the notch is the shell's `card` command and `cards` section.
    static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "agents") { AgentsQA.State(store.state) }
      QA.register(command: "agents") { arguments in store.send(try AgentsQA.action(arguments, in: store.state)) }
    }
  }

  @MainActor
  enum AgentsQA {
    static func action(_ arguments: [String: String], in state: AgentsFeature.State) throws -> AgentsFeature.Action {
      if arguments["heard"] != nil { return .heard(try event(arguments, in: state)) }
      if let open = arguments["open"] { return .openChatsFound(try openChats(open, in: state)) }
      if let outcome = arguments["connect"] { return .connection(.connected(try one(of: outcomes, outcome, "connect"))) }
      return .connection(try one(of: buttons, arguments["press"] ?? "", "press"))
    }

    private static let buttons: [String: AgentsFeature.ConnectionAction] = [
      "connect": .connectTapped, "example": .exampleTapped,
    ]
    private static let outcomes: [String: ClaudeConnection.Outcome] = [
      "connected": .connected, "notInstalled": .notInstalled, "tooOld": .tooOld, "forbidden": .forbidden, "failed": .failed,
    ]
    private static let failures: [String: Failure] = [
      "overloaded": .overloaded, "signIn": .signIn, "payment": .payment, "limit": .limit, "other": .other,
    ]
    private static let statuses: [String: OpenChat.Status] = ["idle": .idle, "working": .working, "waiting": .waiting]

    private static func one<Value>(of values: [String: Value], _ name: String, _ key: String) throws -> Value {
      guard let value = values[name] else {
        throw QAError("agents takes heard=, open=, connect= or press=; \(key)=\(values.keys.sorted().joined(separator: "|"))")
      }
      return value
    }

    /// The chat as the last event left it, or a new one in the Claude app.
    private static func chat(_ id: String, in state: AgentsFeature.State) -> Chat {
      state.chats[id: id]?.chat ?? Chat(id: id, folder: "vortex", home: .claudeApp, hasMod: true)
    }

    private static func openChats(_ argument: String, in state: AgentsFeature.State) throws -> [OpenChat]? {
      guard argument != "none" else { return nil }
      return try argument.split(separator: ",").map { entry in
        let parts = entry.split(separator: ":").map(String.init)
        guard parts.count >= 2 else { throw QAError("open takes <id>:<status>[:deaf],…") }
        var chat = chat(parts[0], in: state)
        // The bridge learns of a chat's mod only from the chat itself.
        if state.chats[id: chat.id] == nil { chat.hasMod = false }
        return OpenChat(
          chat: chat, status: try one(of: statuses, parts[1], "open=<id>:"), isHeard: parts.count == 2
        )
      }
    }

    /// The chat changed by `name=`, `folder=`, `home=claude|none|<bundle id>:<name>` and `old=true`, a terminal without the
    /// mod; then what happens:
    /// - `opened`, `named`, `wrote`, `began`, `stopped`, `goesOn`, `asleep`, `closed`;
    /// - `ended [text=] [recap=] [agents=<still running>] [number=] [question= [answers=a|b] [blocking=true]]
    ///   [tasks=<title>:<prompt>|…]`: without a number its mod takes no words of his own;
    /// - `waits prompt=command|file|page|tool|plan|question|form|signIn|other [text=] [reason=] [count=]`;
    /// - `asks tool=<name> input=<its input as JSON> [lies=<place>] [request=<number>]`: what the bridge makes of it, with an
    ///   answer here or without; a file is there and lies where the input says, or as a hook would tell it (`Ask.lies`);
    /// - `mayAsk [site=|in=<folder>|task=]`: what the app takes long with, or, without any, that it is over;
    /// - `failed failure=overloaded|signIn|payment|limit|other`;
    /// - `measured [fiveHour=] [week=] [context=] [resets=<minutes>]`: percentages; those it names start over in `resets`
    ///   minutes, else when they last said, at first the five hours in two hours, the week in three days.
    private static func event(_ arguments: [String: String], in state: AgentsFeature.State) throws -> ChatEvent {
      guard let id = arguments["chat"], !id.isEmpty else { throw QAError("agents heard=<event> takes chat=<id>") }
      var chat = chat(id, in: state)
      if let name = arguments["name"] { chat.name = name.isEmpty ? nil : name }
      if let folder = arguments["folder"] { chat.folder = folder }
      if let home = arguments["home"] { chat.home = self.home(home) }
      if let old = arguments["old"] { chat.hasMod = old != "true" }
      return ChatEvent(chat: chat, kind: try kind(arguments, in: state))
    }

    private static func home(_ argument: String) -> Chat.Home {
      if argument == "claude" { return .claudeApp }
      let parts = argument.split(separator: ":", maxSplits: 1).map(String.init)
      return .app(argument == "none" ? nil : AppInfo(bundleID: parts[0], name: parts.last ?? argument))
    }

    private static func kind(_ arguments: [String: String], in state: AgentsFeature.State) throws -> ChatEvent.Kind {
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
            runningAgents: Int(arguments["agents"] ?? "") ?? 0,
            tasks: (arguments["tasks"] ?? "").split(separator: "|").enumerated().map { number, task in
              let parts = task.split(separator: ":", maxSplits: 1).map(String.init)
              return SuggestedTask(number: number, title: parts[0], prompt: parts.count > 1 ? parts[1] : "")
            },
            number: Int(arguments["number"] ?? "")
          )
        )
      case "waits": return .waits(try prompt(arguments))
      case "asks": return try asks(arguments)
      case "mayAsk":
        return .mayAsk(
          arguments["site"].map { .site($0) } ?? arguments["in"].map { .folder($0) } ?? arguments["task"].map { .task($0) }
        )
      case "goesOn": return .goesOn
      case "failed": return .failed(try one(of: failures, arguments["failure"] ?? "", "failure"))
      case "measured": return .measured(measure(arguments, in: state))
      case "asleep": return .asleep
      case "closed": return .closed
      default:
        throw QAError("agents takes heard=opened|named|wrote|began|ended|stopped|waits|asks|goesOn|mayAsk|failed|measured|asleep|closed")
      }
    }

    private static func measure(_ arguments: [String: String], in state: AgentsFeature.State) -> Measure {
      func number(_ key: String) -> Int? { arguments[key].flatMap { Int($0) } }
      func limit(_ window: LimitWindow, resets minutes: Int) -> Measure.Limit? {
        // Another reset would be another account's.
        let last = state.settings[window].resetsAt.flatMap { $0 > .now && number("resets") == nil ? $0 : nil }
        return number(window.rawValue).map {
          .init(percent: $0, resetsAt: last ?? .now + 60 * TimeInterval(number("resets") ?? minutes))
        }
      }
      return Measure(
        fiveHour: limit(.fiveHour, resets: 2 * 60), week: limit(.week, resets: 3 * 24 * 60), context: number("context")
      )
    }

    private static func asks(_ arguments: [String: String]) throws -> ChatEvent.Kind {
      let input = try? JSONSerialization.jsonObject(with: Data((arguments["input"] ?? "").utf8)) as? [String: Any]
      guard let tool = arguments["tool"], let input else { throw QAError("asks takes tool=<name> input=<its input as JSON>") }
      var ask = Ask(tool: tool, input: input, isTheApps: true)
      if let path = ask.path { ask.lies(at: arguments["lies"] ?? path + "\n") }
      guard var request = ask.request else { return .waits(ask.prompt) }
      request.number = Int(arguments["request"] ?? "") ?? 1
      return .waits(ask.prompt, request)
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
      var isConnected: Bool
      /// Vortex took the plugin away itself, with the feature.
      var isTakenAway: Bool
      /// The command to `claude` under way, and the one that waits for it.
      var command: String?
      var nextCommand: String?
      /// Why the last click didn't connect.
      var failure: String?
      /// "1 of 3" open chats talk to Vortex; nil: unknown.
      var hearing: String?
      var finishedTasks: String
      /// "5h 72 told": how much of it is used, or "–", and whether the notch has told that it passed its threshold.
      var limits: [String]

      struct Chat: Encodable {
        var id: String
        var name: String?
        var isWorking: Bool
        /// Its cards and lines at the notch, by id.
        var asks: [String]
        var tells: [String]
      }

      init(_ state: AgentsFeature.State) {
        let entry = state.cards[AgentsFeature.id]
        chats = state.chats.map { chat in
          let isIts = { (id: String) in FeatureAgents.Chat.id(ofCard: id) == chat.id }
          return Chat(
            id: chat.id, name: chat.chat.name, isWorking: chat.worksSince != nil,
            asks: entry?.cards.map(\.id).filter(isIts) ?? [], tells: entry?.lines.map(\.id).filter(isIts) ?? []
          )
        }
        isConnected = state.isConnected
        isTakenAway = state.settings.isTakenAway
        command = state.connection.running.map { "\($0)" }
        nextCommand = state.connection.next.map { "\($0)" }
        failure = state.connection.failure.map { "\($0)" }
        hearing = state.open.map { "\($0.count(where: \.isHeard)) of \($0.count)" }
        finishedTasks = state.settings.finishedTasks.rawValue
        limits = [("5h", state.settings.fiveHour), ("w", state.settings.week)].map { name, limit in
          let percent = limit.known(at: .now).map(String.init) ?? "–"
          return "\(name) \(percent)" + (limit.isTold(at: .now) ? " told" : "")
        }
      }
    }
  }
#endif
