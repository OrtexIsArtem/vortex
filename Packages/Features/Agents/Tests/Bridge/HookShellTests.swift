import Foundation
import Testing
import VortexPlatform

@testable import FeatureAgents

/// A permission's hook as Claude Code runs it: in the real shell, with the real `curl` and `stat`, a real socket file and
/// files in a folder of the test's own. The time limit only stops a hang.
@Suite(.timeLimit(.minutes(ProcessInfo.processInfo.environment["CI"] == nil ? 1 : 10)))
final class HookShellTests {
  /// Short, as a socket's path holds 103 bytes, and past macOS's own link to its temporary files.
  let folder: String

  init() throws {
    let made = FileManager.default.temporaryDirectory.appending(path: "vh-\(UUID().uuidString.prefix(8))")
    try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
    folder = try #require(made.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath)
    // `in/<name>` really lies in `out of it/<name>`, and the hook is run in `work`.
    for name in ["out of it", "work"] { try FileManager.default.createDirectory(atPath: "\(folder)/\(name)", withIntermediateDirectories: true) }
    try FileManager.default.createSymbolicLink(atPath: "\(folder)/in", withDestinationPath: "out of it")
  }

  deinit { try? FileManager.default.removeItem(atPath: folder) }

  /// Runs the hook. Vortex answers it with `answer`, hears where the file lies, unless it doesn't `listen` for that, and says
  /// what the person clicked.
  func run(_ answer: String, listens: Bool = true, stat: String = "/usr/bin/stat") async throws -> (place: String?, printed: String) {
    let socket = "\(folder)/s"
    let calls = try LocalSocketClient.liveValue.calls(URL(fileURLWithPath: socket))
    let vortex = Task {
      var place: String?, line: LocalLine?
      for await call in calls {
        switch call.request.path {
        case "/hook": call.answer(HTTPResponse(status: 200, body: Data(answer.utf8)))
        case "/wait/7": line = call.hold()
        default:
          place = call.request.path + " " + String(decoding: call.request.body, as: UTF8.self)
          call.answer(HTTPResponse(status: 200))
        }
        if place != nil || !listens { line?.end("clicked") }
      }
      return place
    }
    let file = try #require(ClaudePlugin(socket: socket).files()[ClaudePluginTests.hooksFile])
    let hooks = try JSONDecoder().decode(ClaudePluginTests.Hooks.self, from: file).hooks
    let command = try #require(hooks["PermissionRequest"]?.first?.hooks.first).command
    let hook = Process(), (body, output) = (Pipe(), Pipe())
    hook.executableURL = URL(fileURLWithPath: "/bin/sh")
    // Its 2 s are over before a busy Mac has answered.
    hook.arguments = ["-c", command.replacingOccurrences(of: "/usr/bin/stat", with: stat).replacingOccurrences(of: "-m 2 ", with: "-m 60 ")]
    hook.currentDirectoryURL = URL(fileURLWithPath: "\(folder)/work")
    (hook.standardInput, hook.standardOutput) = (body, output)
    // It listens once the file is this user's alone.
    while (try? FileManager.default.attributesOfItem(atPath: socket))?[.posixPermissions] as? Int != 0o600 {
      try Task.checkCancellation()
      await Task.yield()
    }
    try hook.run()
    try body.fileHandleForWriting.write(contentsOf: Data("{}".utf8))
    try body.fileHandleForWriting.close()
    // It ends once nobody holds it any more, as Claude Code waits for it.
    let printed = await withCheckedContinuation { read in
      DispatchQueue.global().async { read.resume(returning: output.fileHandleForReading.readDataToEndOfFile()) }
    }
    vortex.cancel()
    return (await vortex.value, String(decoding: printed, as: UTF8.self))
  }

  /// Claude Code asks by itself, as it does without Vortex.
  @Test
  func withoutANumberItEndsAtOnce() async throws {
    #expect(try await run("") == (nil, ""))
  }

  /// A command names no file to look at.
  @Test
  func aNumberAloneIsWaitedFor() async throws {
    #expect(try await run("7", listens: false) == (nil, "clicked\n"))
  }

  /// Whatever stands in a name, the shell only carries it: nothing of it runs, and no letter is lost.
  @Test(arguments: [
    "a.txt", "$(touch x)", "`touch x`", #"it's "me""#, "-rf", " a ", "*", "~", "$HOME", "a;touch x", "a&b|c>x", #"a\nb\"#, "%s%d", "#a",
    "їжак é 日本 😀",
  ])
  func aNameIsOnlyCarried(name: String) async throws {
    let new = try await run("7\n\(folder)/in/\(name)")
    #expect(new == ("/place/7 \(folder)/out of it\n/\(name)", "clicked\n"))
    try Data().write(to: URL(fileURLWithPath: "\(folder)/out of it/\(name)"))
    let there = try await run("7\n\(folder)/in/\(name)")
    #expect(there == ("/place/7 \(folder)/out of it/\(name)\n", "clicked\n"))
    #expect(try FileManager.default.contentsOfDirectory(atPath: "\(folder)/work") == [])
  }

  /// A new file lies in the nearest folder that is there, or where a link leads that is there already.
  @Test
  func whatIsNotThereYet() async throws {
    try FileManager.default.createSymbolicLink(atPath: "\(folder)/link", withDestinationPath: "out of it/new")
    #expect(try await run("7\n\(folder)/link").place == "/place/7 \(folder)/out of it/new\n")
    #expect(try await run("7\n\(folder)/in/a/b c/d").place == "/place/7 \(folder)/out of it\n/a/b c/d")
    #expect(try await run("7\n/no such folder/a").place == "/place/7 ")
  }

  /// A disk that is gone may keep the look for minutes, and nobody waits for it.
  @Test
  func aLookThatHangsKeepsNothing() async throws {
    let hangs = "\(folder)/hangs"
    // Half a minute, or until this folder goes.
    let script = "#!/bin/sh\nn=0; while [ -e \"$0\" ] && [ $n -lt 300 ]; do sleep 0.1; n=$((n + 1)); done"
    try Data(script.utf8).write(to: URL(fileURLWithPath: hangs))
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: hangs)
    #expect(try await run("7\n\(folder)/in/a", listens: false, stat: hangs) == (nil, "clicked\n"))
  }
}
