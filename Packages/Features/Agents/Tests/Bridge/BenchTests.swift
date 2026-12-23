import ComposableArchitecture
import Foundation
import Testing

@testable import FeatureAgents

/// The live bridge with the real Claude Code. A script plays the chats, in a home folder of its own and against a false
/// API: it starts this with `VORTEX_BENCH=<folder>`, writes what to do to the pipe `do` there, a line each, and reads
/// `said`, where the events and the answers come.
struct BenchTests {
  static let folder = ProcessInfo.processInfo.environment["VORTEX_BENCH"].map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }

  @Test(.enabled(if: folder != nil))
  func theRealClaude() async throws {
    let folder = try #require(Self.folder)
    // Never the home folder of whoever runs this: `claude` writes there.
    for home in [ProcessInfo.processInfo.environment["HOME"] ?? "", URL.homeDirectory.path] {
      try #require(URL(fileURLWithPath: home).resolvingSymlinksInPath().path.hasPrefix(folder.path + "/"))
    }
    let said = try FileHandle(forWritingTo: folder.appending(path: "said"))
    @Sendable func say(_ words: Any) { try? said.write(contentsOf: Data("\(words)\n".utf8)) }

    try await withDependencies { $0.context = .live } operation: {
      let connection = LiveConnection(folder: folder.appending(path: "Agents"))
      let bridge = AgentsBridge.live(connection)
      let listening = Task { for await event in bridge.events() { say(event) } }
      for try await line in try FileHandle(forReadingFrom: folder.appending(path: "do")).bytes.lines {
        let words = line.split(separator: " ").map(String.init)
        switch words[0] {
        case "refresh": await say(connection.refresh())
        case "connect": await say(connection.connect())
        case "disconnect": await say(connection.disconnect())
        case "isConnected": await say(connection.isConnected() as Any)
        case "openChats": await say(bridge.openChats() as Any)
        case "answer": await say(bridge.answer(words[1], Int(words[2]) ?? 0, Answer(options: [Int(words[3]) ?? 0])))
        // JSON, as a line's end may be in them.
        case "words", "decideWords":
          let text = try JSONDecoder().decode(String.self, from: Data(line.split(separator: " ", maxSplits: words[0] == "words" ? 3 : 2).last!.utf8))
          if words[0] == "words" {
            await say(bridge.answer(words[1], Int(words[2]) ?? 0, Answer(words: text)))
          } else {
            await bridge.decide(Int(words[1]) ?? 0, .answers([Answer(words: text)]))
            say("decided")
          }
        // "1|0,2+Text": an answer to each question.
        case "decide":
          let answers = words[2].components(separatedBy: "|").map { $0.components(separatedBy: "+") }.map { answer in
            Answer(options: answer[0].split(separator: ",").compactMap { Int($0) }, words: answer.count > 1 ? answer[1] : nil)
          }
          await bridge.decide(Int(words[1]) ?? 0, ["allow": .allow, "deny": .deny][words[2]] ?? .answers(answers))
          say("decided")
        default: Issue.record("\(line)?")
        }
      }
      listening.cancel()
    }
  }
}
