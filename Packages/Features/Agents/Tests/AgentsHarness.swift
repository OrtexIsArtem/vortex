import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// The feature with its notch; the test stands for the chats, the shell and the person.
@MainActor
final class AgentsHarness {
  let store: TestStoreOf<AgentsFeature>
  /// It has a date of its own, which moves with it.
  let clock = ManualClock()
  /// How long the Mac has slept: only the date moved on.
  private let slept = LockIsolated(Duration.zero)
  /// The answers that went to the chats: "<chat> <question's number> <answer>" (`Answer.short`).
  let answers = LockIsolated<[String]>([])
  private let replies = AsyncStream.makeStream(of: Bool.self)
  /// The decisions that went to the bridge: "<request's number> allow", or its answers, one after another: "7 1|0,2+Text".
  let decisions = LockIsolated<[String]>([])
  /// What was asked of Claude Code: "refresh", "listen", "check", "connect", "disconnect". The last three wait for the
  /// test's word: `finds`, `connects` and `disconnects`.
  let commands = LockIsolated<[String]>([])
  private let found = AsyncStream.makeStream(of: Bool?.self)
  private let connected = AsyncStream.makeStream(of: ClaudeConnection.Outcome.self)
  private let disconnected = AsyncStream.makeStream(of: Bool.self)
  let openChats = LockIsolated<[OpenChat]?>(nil)
  let running = LockIsolated<[AppInfo]>([])
  let frontApp = LockIsolated<String?>(nil)
  /// The apps brought forward: "<bundle id> <link>", and the pages opened.
  let opened = LockIsolated<[String]>([])

  init() {
    store = TestStore(initialState: AgentsFeature.State(isRunning: true)) {
      AgentsFeature()
    } withDependencies: {
      [clock, slept, answers, replies, decisions, commands, found, connected, disconnected, openChats, running, frontApp, opened] in
      // The cases of one test would share it.
      $0.defaultInMemoryStorage = InMemoryStorage()
      $0.defaultFileStorage = .inMemory
      $0.continuousClock = clock
      $0.awakeTime = { clock.now.offset }
      $0.date = DateGenerator { Self.start.addingTimeInterval((clock.now.offset + slept.value) / .seconds(1)) }
      $0.agentsBridge.answer = { chat, question, answer in
        answers.withValue { $0.append("\(chat) \(question) \(answer.short)") }
        return await replies.stream.first { _ in true } ?? false
      }
      $0.agentsBridge.decide = { request, decision in
        let said = if case let .answers(answers) = decision { answers.map(\.short).joined(separator: "|") } else { "\(decision)" }
        decisions.withValue { $0.append("\(request) \(said)") }
      }
      $0.agentsBridge.events = {
        commands.withValue { $0.append("listen") }
        return .never
      }
      $0.agentsBridge.openChats = { openChats.value }
      $0.claudeConnection.refresh = { commands.withValue { $0.append("refresh") } }
      $0.claudeConnection.isConnected = {
        commands.withValue { $0.append("check") }
        return await found.stream.first { _ in true } ?? nil
      }
      $0.claudeConnection.connect = {
        commands.withValue { $0.append("connect") }
        return await connected.stream.first { _ in true } ?? .failed
      }
      $0.claudeConnection.disconnect = {
        commands.withValue { $0.append("disconnect") }
        return await disconnected.stream.first { _ in true } ?? false
      }
      $0.notchCardClient.answers = { _ in .finished }
      $0.fileClient.open = { url in opened.withValue { $0.append(url.absoluteString) } }
      $0.activeAppClient.frontmost = { frontApp.value }
      $0.appsClient.app = { id in running.value.first { $0.bundleID == id } }
      $0.appsClient.open = { app, link in
        opened.withValue { $0.append([app, link?.absoluteString].compactMap { $0 }.joined(separator: " ")) }
      }
    }
    store.exhaustivity = .off
    store.timeout = .seconds(60)
  }

  /// Nine in the morning wherever the test runs: some hours later it is still the same day.
  nonisolated static let start = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_766_400_000)) + 9 * 3600

  var cards: [NotchCard] { store.state.cards[AgentsFeature.id]?.cards ?? [] }
  var lines: [NotchLine] { store.state.cards[AgentsFeature.id]?.lines ?? [] }
  /// What it shows in the closed notch's ears.
  var markers: NotchIndicator? { store.state.indicators[AgentsFeature.id] }

  func set(_ change: (inout AgentsSettings) -> Void) {
    store.state.$settings.withLock { change(&$0) }
  }

  func hear(_ kind: ChatEvent.Kind, from chat: Chat = .test()) async {
    await store.send(.heard(ChatEvent(chat: chat, kind: kind)))
  }

  /// A turn that begins now and ends after `time`.
  func works(_ time: Duration, chat: Chat = .test(), ends: ChatEvent.Kind = .says()) async {
    await hear(.began, from: chat)
    await clock.advance(by: time)
    await hear(ends, from: chat)
  }

  /// Time passes, with a stop at every moment the notch changes at: the feature sleeps until then.
  func pass(_ duration: Duration) async {
    let end = clock.now.offset + duration
    while let moment = store.state.nextChange(after: store.dependencies.date.now), !Task.isCancelled {
      let wakes = Duration.seconds(moment.timeIntervalSince(Self.start)) - slept.value
      guard wakes <= end else { break }
      await wait { clock.deadlines.contains(wakes) }
      clock.move(to: wakes)
      await store.receive(\.timePassed)
    }
    clock.move(to: end)
  }

  /// For what an effect brings in its own time. A test past its time limit is cancelled, and nothing else ends the wait.
  func wait(until condition: () -> Bool) async {
    while !condition(), !Task.isCancelled { await Task.yield() }
  }

  /// The lid is closed for so long.
  func sleeps(_ time: Duration) {
    slept.withValue { $0 += time }
  }

  /// All that the last action has set off has come, if anything has.
  func settle() async {
    await store.finish()
    await store.skipReceivedActions(strict: false)
  }

  /// A line passes unopened, or its app shows the same.
  func passes(_ line: String, isSeen: Bool = false) async {
    await store.send(.notch(.lineEnded(line, isSeen: isSeen)))
  }

  /// A click on the card's button, as the shell tells of it.
  func press(_ button: String, on card: String) async {
    await store.send(.notch(.pressed(card: card, button: button)))
  }

  func finds(_ isConnected: Bool?) async {
    found.continuation.yield(isConnected)
    await store.receive(\.connection.checked)
  }

  func connects(_ outcome: ClaudeConnection.Outcome) async {
    connected.continuation.yield(outcome)
    await store.receive(\.connection.connected)
  }

  func disconnects(_ isDone: Bool) async {
    disconnected.continuation.yield(isDone)
    await store.receive(\.connection.disconnected)
  }

  /// He has written an answer of his own.
  func write(_ text: String, on card: String) async {
    await store.send(.notch(.wrote(card: card, text: text)))
  }

  /// He has ticked these rows, and maybe written something of his own.
  func choose(_ rows: [String], _ text: String? = nil, on card: String) async {
    await store.send(.notch(.chose(card: card, rows: rows, text: text)))
  }

  /// The chat says whether it has taken the answer.
  func reply(_ isTaken: Bool) async {
    replies.continuation.yield(isTaken)
    await store.receive(\.answered)
  }
}

extension Chat {
  static func test(
    _ id: String = "a", name: String? = "Fix the login tests", home: Home = .claudeApp, hasMod: Bool = true
  ) -> Chat {
    Chat(id: id, folder: "vortex", name: name, home: home, hasMod: hasMod)
  }
}

extension Request {
  static func test(
    _ number: Int, _ prompt: Prompt = .command("git push", reason: "Publish the fix"), lines: [String]? = ["git push"]
  ) -> Request {
    Request(number: number, prompt: prompt, lines: lines?.map { .init(text: $0) }, questions: [])
  }

  /// Claude asks: each question by its words, with its options.
  static func asks(_ number: Int, _ questions: Question...) -> Request {
    Request(number: number, prompt: .question(questions[0].title, count: questions.count), lines: [], questions: questions)
  }
}

extension Request.Question {
  static func test(_ title: String, _ options: String..., takesSeveral: Bool = false) -> Self {
    Self(title: title, options: options.map { .init(title: $0) }, takesSeveral: takesSeveral)
  }
}

extension Answer {
  /// "0,2", and with his own words "0,2+Text"; those alone "Text".
  var short: String {
    [options.isEmpty ? nil : options.map(String.init).joined(separator: ","), words].compactMap { $0 }.joined(separator: "+")
  }
}

extension AppInfo {
  static let iTerm = AppInfo(bundleID: "com.googlecode.iterm2", name: "iTerm2")
}

extension ChatEvent.Kind {
  /// It stands still for what can be answered here.
  static func waits(_ request: Request) -> Self { .waits(request.prompt, request) }

  /// A turn ends with the box of the Claude app.
  static func asks(
    _ title: String = "Push two commits?", _ answers: [String] = ["Push", "Not yet"], number: Int = 1,
    recap: String? = "Tests are green.", isBlocking: Bool = false, agents: Int = 0, takesWords: Bool = false
  ) -> Self {
    .ended(
      TurnEnd(
        isAnswer: true,
        question: Question(number: number, title: title, answers: answers, isBlocking: isBlocking),
        recap: recap, text: "", runningAgents: agents, number: takesWords ? number : nil
      )
    )
  }

  /// A turn ends without the box.
  static func says(_ text: String = "All done.", recap: String? = nil, agents: Int = 0, number: Int? = nil) -> Self {
    .ended(TurnEnd(isAnswer: true, question: nil, recap: recap, text: text, runningAgents: agents, number: number))
  }

  /// The person stops the turn.
  static let stopped = Self.ended(TurnEnd(isAnswer: false, question: nil, recap: nil, text: "", runningAgents: 0))
}
