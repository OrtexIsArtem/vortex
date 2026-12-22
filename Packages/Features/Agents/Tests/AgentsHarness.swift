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
  let clock = TestClock()
  /// The answers that went to the chats: "<chat> <question's number> <answer's index>".
  let answers = LockIsolated<[String]>([])
  private let replies = AsyncStream.makeStream(of: Bool.self)
  let running = LockIsolated<[AppInfo]>([])
  let frontApp = LockIsolated<String?>(nil)
  /// The apps brought forward: "<bundle id> <link>".
  let opened = LockIsolated<[String]>([])

  init() {
    store = TestStore(initialState: AgentsFeature.State(isRunning: true)) {
      AgentsFeature()
    } withDependencies: { [clock, answers, replies, running, frontApp, opened] in
      // The cases of one test would share it.
      $0.defaultInMemoryStorage = InMemoryStorage()
      $0.defaultFileStorage = .inMemory
      $0.continuousClock = clock
      $0.date = DateGenerator {
        Self.start.addingTimeInterval(TestClock<Duration>.Instant().duration(to: clock.now) / .seconds(1))
      }
      $0.agentsBridge.answer = { chat, question, index in
        answers.withValue { $0.append("\(chat) \(question) \(index)") }
        return await replies.stream.first { _ in true } ?? false
      }
      $0.activeAppClient.frontmost = { frontApp.value }
      $0.appsClient.running = { running.value }
      $0.appsClient.open = { app, link in
        opened.withValue { $0.append([app, link?.absoluteString].compactMap { $0 }.joined(separator: " ")) }
      }
    }
    store.exhaustivity = .off
    store.timeout = .seconds(60)
  }

  nonisolated static let start = Date(timeIntervalSince1970: 1_766_400_000)

  var cards: [NotchCard] { store.state.cards[AgentsFeature.id]?.cards ?? [] }
  var lines: [NotchLine] { store.state.cards[AgentsFeature.id]?.lines ?? [] }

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

  /// A line of an error passes unopened.
  func passes(_ line: String) async {
    await store.send(.notch(.lineEnded(line)))
    await store.receive(\.errorPassed)
  }

  /// A click on the card's button, as the shell tells of it.
  func press(_ button: String, on card: String) async {
    await store.send(.notch(.pressed(card: card, button: button)))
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

extension AppInfo {
  static let iTerm = AppInfo(bundleID: "com.googlecode.iterm2", name: "iTerm2")
}

extension ChatEvent.Kind {
  /// A turn ends with the box of the Claude app.
  static func asks(
    _ title: String = "Push two commits?", _ answers: [String] = ["Push", "Not yet"], number: Int = 1,
    recap: String? = "Tests are green.", isBlocking: Bool = false, agents: Int = 0
  ) -> Self {
    .ended(
      TurnEnd(
        isAnswer: true,
        question: Question(number: number, title: title, answers: answers, isBlocking: isBlocking),
        recap: recap, text: "", runningAgents: agents
      )
    )
  }

  /// A turn ends without the box.
  static func says(_ text: String = "All done.", recap: String? = nil, agents: Int = 0) -> Self {
    .ended(TurnEnd(isAnswer: true, question: nil, recap: recap, text: text, runningAgents: agents))
  }

  /// The person stops the turn.
  static let stopped = Self.ended(TurnEnd(isAnswer: false, question: nil, recap: nil, text: "", runningAgents: 0))
}
