import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

// What the feature's two halves say to each other. The bridge (Bridge/) turns Claude Code's messages into events of its
// chats, and the person's answer back into what a chat takes; the feature turns events into cards and lines. The bridge
// knows of cards only what one can show whole (Core's WordForWord.swift), the feature nothing of hooks, sockets or
// commands.

/// One session of Claude Code.
struct Chat: Equatable, Sendable, Identifiable {
  enum Home: Equatable, Sendable {
    case claudeApp
    /// A terminal or VS Code that runs now; nil: unknown, nothing to bring forward.
    case app(AppInfo?)
  }

  /// The session's, a UUID.
  var id: String
  /// The project's, its last part.
  var folder: String
  /// Nil until Claude Code has one.
  var name: String?
  var home: Home
  /// It says at once when a wait is over, and takes answers; an old terminal doesn't.
  var hasMod: Bool
}

/// Something a chat said.
///
/// - Any event may be the first of its chat, and may come twice; the second time it changes nothing. Every event carries
///   the chat as it is now.
/// - `began` without `wrote` before it: our answer, a timer or a background task. After our own answer `began` may come
///   before `answer` returns.
/// - A question is alive until `wrote`, an `ended` that isn't an answer, or an `ended` with another question. `asleep`
///   leaves it, but it can't be answered any more.
/// - A wait ends with `goesOn`, `asleep` or `closed` and with nothing else; another one takes its place. Without the mod it
///   may end with nothing at all.
struct ChatEvent: Equatable, Sendable {
  enum Kind: Equatable, Sendable {
    /// It starts, or is back after it slept.
    case opened
    /// Nothing happened but that its name came.
    case named
    /// The person wrote in the chat itself.
    case wrote
    /// A turn begins, whoever began it: the person, our answer, a timer, a background task.
    case began
    /// What `answer` had given up on has reached it after all, by its number.
    case took(Int)
    case ended(TurnEnd)
    /// It stands still until the person answers, in the chat or, with a request, from here (`decide`); again: now more is
    /// known.
    case waits(Prompt, Request? = nil)
    /// That wait is over.
    case goesOn
    /// The turn ended with an error.
    case failed(Failure)
    /// The Claude app takes long with this and may be asking the person about it; nil: that is over.
    case mayAsk(AppsQuestion?)
    /// What Claude Code measured after an answer. It isn't something the chat did: `lastEvent` stays.
    case measured(Measure)
    /// The Claude app stopped its idle process; the chat is still there.
    case asleep
    case closed
  }

  var chat: Chat
  var kind: Kind
}

struct TurnEnd: Equatable, Sendable {
  /// False: the person stopped it.
  var isAnswer: Bool
  /// The next-step box of the Claude app.
  var question: Question?
  /// The box's words beside it.
  var recap: String?
  /// The answer's last 2,000 characters.
  var text: String
  /// They work on in the background and wake the chat.
  var runningAgents: Int
  /// What Claude suggests to do in a chat of its own.
  var tasks: [SuggestedTask] = []
  /// From now on `answer` names by it what the chat asks, in the box or in its own words, now or before. Nil: nothing can
  /// be answered, or its mod is an older one, which takes no words.
  var number: Int?
}

/// The Claude app shows it with "Start session" and "Do it here", and nobody waits for the answer.
struct SuggestedTask: Equatable, Sendable {
  /// `answer` names it by the number, which no question of the chat has.
  var number: Int
  var title: String
  /// What the chat of its own would be told.
  var prompt: String
}

struct Question: Equatable, Sendable {
  /// `answer` names it by the number.
  var number: Int
  var title: String
  /// None to two; the app's own actions (commit, merge…) are left out.
  var answers: [String]
  /// Work stands still until it is answered.
  var isBlocking: Bool
}

/// What a chat that stands still waits for.
enum Prompt: Equatable, Sendable {
  case command(String, reason: String?)
  /// To change the file of this name.
  case file(String)
  case read(String)
  case write(String)
  case page(String)
  case search(String)
  case tool(String)
  case app(AppsTool)
  case plan(String)
  case question(String, count: Int)
  case form(server: String, message: String?, isSignIn: Bool)
  /// Only that it waits.
  case other

  /// Why a command runs, if the card can say it above the box: in a short line that hides nothing. Any other stands in the
  /// box with all the rest.
  var reasonAbove: String? {
    guard case let .command(_, reason?) = self, NotchCard.canShow(reason, upTo: 100) else { return nil }
    return reason
  }
}

/// What the Claude app asks and tells nobody.
enum AppsQuestion: Equatable, Sendable {
  /// Whether Claude may open it.
  case site(String)
  /// Whether the person trusts this folder, in which a new chat is to start.
  case folder(String)
  /// Whether a new chat is to do this task.
  case task(String)
}

/// What the Claude app's own tools do, which has no name for people.
enum AppsTool: Equatable, Sendable {
  case letIntoFolder, moveChat, archiveChat, deleteChats, stopChat
}

/// Something a chat stands still for that can be answered from here.
struct Request: Equatable, Sendable {
  struct Question: Equatable, Sendable {
    struct Option: Equatable, Sendable {
      var title: String
      var text: String?
      /// What it would look like, line by line, as Claude drew it.
      var sample: [String] = []
    }

    /// None of the others in its request has the same.
    var title: String
    /// Two to four.
    var options: [Option]
    /// Any number of them may be the answer.
    var takesSeveral = false
  }

  /// No other request of any chat ever has it.
  var number: Int
  var prompt: Prompt
  /// All that is asked, word for word, as only what stands there can be allowed; none for a question. Nil: the card can't
  /// show it whole, or only the chat's own window says all of it, or it is a plan. Then it can still be refused.
  var lines: [NotchCard.Box.Line]?
  /// The one to four that Claude asks together; none for a permission.
  var questions: [Question]
  /// Whether the file that Claude wants to write is there yet; nil when it wants something else.
  var isNew: Bool?
}

/// To a question: what the person has chosen, by its place, and what he wrote himself, as he wrote it. Never neither, and only
/// one thing where the question doesn't take several.
struct Answer: Equatable, Sendable {
  var options: [Int] = []
  var words: String?
}

enum Decision: Equatable, Sendable {
  case allow, deny
  /// To each question of the request, in their order.
  case answers([Answer])
}

enum Failure: Equatable, Sendable {
  case overloaded, signIn, payment, limit, other
}

struct Measure: Equatable, Sendable {
  struct Limit: Equatable, Sendable {
    /// 0…100, rounded down.
    var percent: Int
    var resetsAt: Date?
  }

  /// The account's, the same in every chat; nil: this answer didn't tell.
  var fiveHour: Limit?
  var week: Limit?
  /// How full this chat is, 0…100.
  var context: Int?
}

/// A chat that is open now.
struct OpenChat: Equatable, Sendable {
  enum Status: Equatable, Sendable {
    case idle, working, waiting
  }

  var chat: Chat
  /// Nil: the chat has said something since `claude` was asked, which is newer.
  var status: Status?
  var isHeard: Bool
}

/// Claude Code's chats: what they say, and the answers to their questions.
@DependencyClient
struct AgentsBridge: Sendable {
  /// Listens for as long as the stream is read.
  var events: @Sendable () -> AsyncStream<ChatEvent> = { .finished }
  /// True once the chat has taken the answer; false: refused, out of reach, or silent for 2 s.
  var answer: @Sendable (_ chat: Chat.ID, _ question: Int, _ answer: Answer) async -> Bool = { _, _, _ in false }
  /// Answers a request that still waits; what comes of it the chat's events tell.
  var decide: @Sendable (_ request: Int, _ decision: Decision) async -> Void
  /// Asks `claude agents --json`; nil: no answer.
  var openChats: @Sendable () async -> [OpenChat]? = { nil }
}

/// Vortex's plugin in Claude Code: with it Claude Code is connected.
@DependencyClient
struct ClaudeConnection: Sendable {
  enum Outcome: Equatable, Sendable {
    case connected, notInstalled, tooOld, forbidden, failed
  }

  /// Takes the plugin out of Claude Code by hand, in Terminal.
  static let removeCommand = "claude plugin marketplace remove vortex-local"

  var connect: @Sendable () async -> Outcome = { .failed }
  var disconnect: @Sendable () async -> Bool = { false }
  /// Nil: `claude` didn't answer.
  var isConnected: @Sendable () async -> Bool? = { nil }
  /// Writes the plugin's files anew if this Vortex brings others.
  var refresh: @Sendable () async -> Void
}

extension DependencyValues {
  var agentsBridge: AgentsBridge {
    get { self[AgentsBridge.self] }
    set { self[AgentsBridge.self] = newValue }
  }

  var claudeConnection: ClaudeConnection {
    get { self[ClaudeConnection.self] }
    set { self[ClaudeConnection.self] = newValue }
  }
}
