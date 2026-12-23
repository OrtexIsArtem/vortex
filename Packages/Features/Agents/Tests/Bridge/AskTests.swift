import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// What a permission's card shows of its request, and what goes back to Claude Code.
struct AskTests {
  /// The box, a line each: "−" and "+" stand for what goes and what comes; nil: it can't be allowed here.
  func box(_ tool: String, _ input: [String: Any]) -> [String]? {
    marked(Ask(tool: tool, input: input))
  }

  /// Its lines with their marks.
  func marked(_ ask: Ask) -> [String]? {
    let marks: [NotchCard.Box.Line.Kind: String] = [.removed: "−", .added: "+", .place: "→ "]
    return ask.request?.lines?.map { (marks[$0.kind] ?? "") + $0.text }
  }

  func questions(_ questions: [[String: Any]]) -> [Request.Question]? {
    Ask(tool: "AskUserQuestion", input: ["questions": questions]).request?.questions
  }

  func question(_ change: (inout [String: Any]) -> Void = { _ in }) -> [String: Any] {
    var question: [String: Any] = [
      "question": "Which color?", "header": "Color", "multiSelect": false,
      "options": [["label": "Red", "description": "warm"], ["label": "Blue"]],
    ]
    change(&question)
    return question
  }

  // MARK: - What is shown

  @Test
  func everyToolByItsLines() {
    let bash = Ask(tool: "Bash", input: ["command": "cd app\nmake test", "description": "Run the tests", "timeout": 5000])
    #expect(bash.prompt == .command("cd app\nmake test", reason: "Run the tests") && bash.request?.prompt == bash.prompt)
    #expect(bash.request?.lines?.map(\.text) == ["cd app", "make test", "timeout: 5000"])
    let edit: [String: Any] = ["file_path": "/Users/me/proj/Login.swift", "old_string": "let a = 1\nlet b = 2", "new_string": "let a = 2"]
    let shown = ["/Users/me/proj/Login.swift", "−let a = 1", "−let b = 2", "+let a = 2"]
    #expect(box("Edit", edit) == shown)
    // As it does anyway: that says nothing.
    #expect(box("Edit", edit.merging(["replace_all": false]) { $1 }) == shown)
    #expect(box("Edit", edit.merging(["replace_all": true]) { $1 }) == shown + ["replace_all: true"])
    #expect(box("Write", ["file_path": "/a.txt", "content": "one\n\ntwo"]) == ["/a.txt", "+one", "+", "+two"])
    // No line comes after the last line break; in a change it may be all that changes.
    for (content, lines) in ["one\n\n": ["+one", "+"], "one\n": ["+one"], "\n": ["+"], "": ["+"]] {
      #expect(box("Write", ["file_path": "/a.txt", "content": content]) == ["/a.txt"] + lines)
    }
    #expect(box("Edit", ["file_path": "/a", "old_string": "b", "new_string": "b\n"]) == ["/a", "−b", "+b", "+"])
    #expect(box("NotebookEdit", ["notebook_path": "/a.ipynb", "new_source": "x", "cell_id": "7"]) == ["/a.ipynb", "+x", "cell_id: 7"])
    #expect(box("WebFetch", ["url": "https://example.com/a", "prompt": "Sum up"]) == ["https://example.com/a", "prompt: Sum up"])
    #expect(box("WebSearch", ["query": "swift 6", "mode": "extended"]) == ["swift 6", "mode: extended"])
    #expect(box("mcp__github__create_issue", ["title": "Bug", "labels": ["a", "b"]])
      == ["github: create_issue", #"labels: ["a","b"]"#, "title: Bug"])
    #expect(box("mcp__x__a__b_c", [:]) == ["x: a__b_c"])
    #expect(box("Skill", [:]) == ["Skill"])
  }

  /// The Claude app's own tools are called by what they do, and the frame has the rest.
  @Test
  func theAppsToolsAreCalledByWhatTheyDo() {
    func ask(_ tool: String, _ input: [String: Any]) -> Ask { Ask(tool: tool, input: input, isTheApps: true) }
    let folder = "mcp__ccd_directory__request_directory"
    #expect(ask(folder, [:]).prompt == .app(.letIntoFolder) && ask(folder, [:]).request?.lines == [])
    #expect(marked(ask(folder, ["path": "/Users/me/notes", "x": 1])) == ["/Users/me/notes", "x: 1"])
    #expect(ask("mcp__ccd_directory__change_directory", ["path": "/a"]).prompt == .app(.moveChat))
    // Which chats would be gone only the app's own card says, and so it is with another one that has only its number here.
    let delete = ask("mcp__ccd_session_mgmt__delete_session", ["session_ids": ["local_1"], "session": "Tidy up"])
    #expect(delete.prompt == .app(.deleteChats) && delete.request != nil && marked(delete) == nil)
    for (tool, prompt) in ["mcp__ccd_session_mgmt__archive_session": Prompt.app(.archiveChat), "mcp__ccd_session_mgmt__stop_session": .app(.stopChat)] {
      let named = ask(tool, ["session_id": "local_1", "session": "Tidy up"])
      #expect(named.prompt == prompt && marked(named) == ["session: Tidy up", "session_id: local_1"])
      for nameless in [["session_id": "local_1"], ["session_id": "local_1", "session": " "]].map({ ask(tool, $0) }) {
        #expect(nameless.prompt == prompt && nameless.request != nil && marked(nameless) == nil)
      }
      // Another server may call itself the same.
      let other = Ask(tool: tool, input: ["session_id": "local_1"])
      #expect(other.prompt == .tool("ccd session mgmt") && marked(other) != nil)
    }
    for tool in ["navigate", "preview_start"].map({ "mcp__Claude_Browser__" + $0 }) {
      #expect(ask(tool, ["url": "https://a.b", "tabId": "1"]).prompt == .page("https://a.b"))
      #expect(marked(ask(tool, ["url": "https://a.b", "tabId": "1"])) == ["https://a.b", "tabId: 1"])
      // This one runs a server of the project's.
      #expect(ask(tool, ["name": "dev"]).prompt == .tool("Claude Browser"))
    }
  }

  /// Whose tool it is Claude Code tells: any server can take any name.
  @Test
  func onlyTheAppsOwnServerIsTheApp() {
    func prompt(_ server: String) -> Prompt? { ask(#"{}"#, of: "mcp__ccd_directory__request_directory", more: server)?.prompt }
    #expect(prompt(#","mcp_server":{"name":"ccd_directory","source":"sdk","built_in":true}"#) == .app(.letIntoFolder))
    for server in ["", #","mcp_server":{"name":"ccd_directory","source":"project"}"#, #","mcp_server":"sdk""#] {
      #expect(prompt(server) == .tool("ccd directory"), "\(server)")
    }
  }

  /// One we don't know may be the one that matters.
  @Test(arguments: [
    ("Bash", "command"), ("Edit", "file_path"), ("Write", "file_path"), ("NotebookEdit", "notebook_path"), ("WebFetch", "url"),
    ("mcp__x__y", "title"),
  ])
  func everyFieldIsShown(tool: String, main: String) {
    let lines = box(tool, [main: "/a", "made_up": ["b": 1, "a": [true, NSNull()]], "dangerous": true]) ?? []
    #expect(Set(lines).isSuperset(of: ["dangerous: true", #"made_up: {"a":[true,null],"b":1}"#]))
    // The tool's name stands in for what it works on when that isn't a text. Without a path to look at there is no box.
    let isFile = ["Edit", "Write", "NotebookEdit"].contains(tool)
    let name = tool == "mcp__x__y" ? "x: y" : tool
    #expect(box(tool, [main: 7, "description": "x"]) == (isFile ? nil : [name] + ["\(main): 7", "description: x"].sorted()))
  }

  /// The next lines of a text can't pass for other fields.
  @Test
  func aFieldLooksLikeOne() {
    #expect(box("mcp__x__y", ["title": "Bug\nprivate: true"]) == ["x: y", "title: Bug", "  private: true"])
    #expect(box("mcp__x__y", ["title": "Bug\r\nprivate: true"]) == ["x: y", "title: Bug⟨U+000D⟩", "  private: true"])
    #expect(box("mcp__x__y", ["title\nprivate": true]) == ["x: y", "title", "  private: true"])
  }

  /// As Claude wrote it: 19.99 isn't 19.989999999999998.
  @Test
  func aNumberIsShownAsItIs() throws {
    let input = try JSONSerialization.jsonObject(with: Data(#"{"a":19.99,"b":[0.1,-5,5000,true,null,12345678901234567890123]}"#.utf8))
    #expect(try box("x", #require(input as? [String: Any])) == ["x", "a: 19.99", "b: [0.1,-5,5000,true,null,12345678901234567890123]"])
  }

  /// As deep as a message may be.
  @Test
  func theDeepestInputIsShown() throws {
    let note = String(repeating: #"{"a":"#, count: HTTPRequest.maxDepth) + "1" + String(repeating: "}", count: HTTPRequest.maxDepth)
    let input = try JSONSerialization.jsonObject(with: Data(#"{"note":\#(note)}"#.utf8))
    #expect(try box("x", #require(input as? [String: Any])) == ["x", "note: \(note)"])
  }

  /// A character that draws nothing could hide what a command does.
  @Test
  func whatCantBeSeenIsWrittenOut() {
    for (hidden, shown) in [
      "\u{202E}": "202E", "\u{200B}": "200B", "\u{E0041}": "E0041", "\u{3164}": "3164", "\r": "000D", "\u{1B}": "001B",
      "\u{2028}": "2028", "\u{FFF9}": "FFF9", "\u{2800}": "2800", "\u{FFFC}": "FFFC", "\u{F850}": "F850", "\u{E00}": "0E00",
    ] {
      #expect(box("Bash", ["command": "rm \(hidden)a"]) == ["rm ⟨U+\(shown)⟩a"])
      #expect(box("x", ["a": ["\(hidden)": "\(hidden)"]])?.last?.components(separatedBy: "⟨U+\(shown)⟩").count == 3 || hidden < " ")
    }
    for plain in ["їжак", "é", "e\u{0301}", "a\tb", "a\u{00A0}b", "日本", "😀"] { #expect(box("Bash", ["command": plain]) == [plain]) }
    // The title says the file's name.
    #expect(Ask(tool: "Edit", input: ["file_path": "/a/x\u{202E}fdp.sh"]).prompt == .file("x⟨U+202E⟩fdp.sh"))
  }

  /// Claude Code would allow a folder from now on, but not the command itself: then its own dialog says where that leads, as
  /// through a link, and a hook isn't told. Whatever the command says of it changes nothing.
  @Test
  func aCommandThatLeadsElsewhereIsOnlyForTheChat() {
    func box(_ suggestions: [[String: Any]]) -> [String]? {
      marked(Ask(tool: "Bash", input: ["command": "touch out/a # not in /b"], suggestions: suggestions))
    }
    func rule(_ tool: String, _ content: String) -> [String: Any] { ["type": "addRules", "rules": [["toolName": tool, "ruleContent": content]]] }
    let itself = rule("Bash", "touch *"), read = rule("Read", "//b/**")
    let folder: [String: Any] = ["type": "addDirectories", "directories": ["/b"]], mode: [String: Any] = ["type": "setMode", "mode": "acceptEdits"]
    for suggestions in [[folder], [folder, mode], [read], [read, folder]] { #expect(box(suggestions) == nil) }
    for suggestions in [[], [mode], [itself], [itself, folder, mode], [itself, read], [["type": "addRules"], [:]]] {
      #expect(box(suggestions) == ["touch out/a # not in /b"])
    }
  }

  /// What the hook has found of a file stands at the top where the request says another path: a link leads elsewhere.
  @Test
  func whereAFileReallyLiesStandsAtTheTop() {
    func box(_ path: String, _ real: String, _ rest: String = "", tool: String = "Read", key: String = "file_path") -> [String]? {
      var ask = Ask(tool: tool, input: [key: path], suggestions: [["directories": ["/elsewhere"]]])
      #expect(ask.path == path && ask.request != nil)
      ask.lies(at: "\(real)\n\(rest)")
      #expect(ask.path == nil)
      return marked(ask)
    }
    for (tool, key) in ["Read": "file_path", "Edit": "file_path", "Write": "file_path", "NotebookEdit": "notebook_path"] {
      let same = box("/a/b c", "/a/b c", tool: tool, key: key)
      #expect(same != nil && box("/a/b c", "/a", "/b c", tool: tool, key: key) == same)
      #expect(box("/a/b c", "/x", "/b c", tool: tool, key: key) == ["→ /x/b c"] + (same ?? []))
    }
    // Also to a folder that the path itself lies in.
    #expect(box("/a/b/c", "/a", "/c")?.first == "→ /a/c" && box("/a/b", "/a")?.first == "→ /a")
    // macOS keeps these there itself.
    #expect(box("/tmp/a", "/private/tmp/a") == ["Read", "file_path: /tmp/a"])
    #expect(box("/private/tmp/a", "/tmp/a")?.first == "→ /tmp/a")
    #expect(box("/a", "/b\u{202E}")?.first == "→ /b⟨U+202E⟩")
  }

  /// A file that is written whole takes the place of the one that is there.
  @Test
  func aWriteKnowsWhetherItsFileIsThere() {
    func isNew(_ found: String, tool: String = "Write") -> Bool? {
      var ask = Ask(tool: tool, input: ["file_path": "/a/b"])
      ask.lies(at: found)
      #expect(ask.request != nil)
      return ask.request?.isNew
    }
    #expect(isNew("/a\n/b") == true && isNew("/a/b\n") == false && isNew("/c\n") == false)
    #expect(isNew("/a/b\n", tool: "Edit") == nil && isNew("/a\n/b", tool: "Read") == nil)
    #expect(Ask(tool: "Bash", input: ["command": "ls"]).request?.isNew == nil)
  }

  /// Then a click could allow another file than the card says.
  @Test
  func whereNobodyKnowsIsOnlyForTheChat() {
    for found in ["", "\n", "\n/a/b", "/a/b", "/a\n/b\n", "/a/c\nd\n", "a\n/b", "/\n/b", "/a\n/../b", "/\u{5D0}\n"] {
      var ask = Ask(tool: "Write", input: ["file_path": "/a/b"])
      ask.lies(at: found)
      #expect(ask.path == nil && marked(ask) == nil && ask.answer(.allow) == nil && ask.answer(.deny) != nil, "\(found)")
      #expect(ask.request?.isNew == nil, "\(found)")
    }
    // What the shell would take for another path than Claude Code.
    let long = "/" + String(repeating: "a", count: 1024)
    for path in ["", "a", "~/a", "/", "/a/", "//a", "/a//b", "/a/./b", "/a/../b", "/a\nb", "/a\n", "/a\r\nb", "/a/..", long] {
      #expect(box("Read", ["file_path": path]) == nil && box("NotebookEdit", ["notebook_path": path]) == nil, "\(path)")
    }
    #expect(box("Edit", ["old_string": "a"]) == nil && box("Edit", ["file_path": 7]) == nil)
    #expect(box("Read", ["file_path": "/a/...b/.c"]) != nil && box("Read", ["file_path": String(long.dropLast())]) != nil)
  }

  /// Only these four work on one file. All the rest is as it was.
  @Test
  func nothingElseIsLookedAt() {
    for (tool, input) in [("Bash", ["command": "ls"]), ("Glob", ["path": "/a"]), ("mcp__x__y", ["file_path": "/a"])] {
      #expect(Ask(tool: tool, input: input).path == nil && box(tool, input) != nil)
    }
  }

  // MARK: - What only the chat can answer

  @Test
  func tooLongIsOnlyForTheChat() {
    func lines(_ count: Int) -> String { Array(repeating: "x", count: count).joined(separator: "\n") }
    #expect(box("Bash", ["command": lines(200)])?.count == 200)
    #expect(box("Bash", ["command": lines(201)]) == nil)
    #expect(box("Bash", ["command": lines(199), "timeout": 1])?.count == 200)
    #expect(box("Bash", ["command": lines(200), "timeout": 1]) == nil)
    #expect(box("Bash", ["command": String(repeating: "x", count: 20_000)])?.count == 1)
    #expect(box("Bash", ["command": String(repeating: "x", count: 20_001)]) == nil)
  }

  /// A heap of marks covers the lines around its letter. No language needs so many: `ậ` has two, `ᾧ` three.
  @Test
  func aHeapOfMarksIsOnlyForTheChat() {
    func marks(_ mark: String, _ count: Int) -> [String]? {
      box("Bash", ["command": "rm -rf x\ne" + String(repeating: mark, count: count)])
    }
    for mark in ["\u{301}", "\u{323}", "\u{33D}"] { #expect(marks(mark, 3) != nil && marks(mark, 4) == nil) }
    // They stand in one another's place.
    #expect(box("Bash", ["command": "echo မြွှော ស្ត្រី र्त्स्न्या กี่"]) != nil)
  }

  /// Emoji, flags and many letters of India are put together of parts, and are drawn slowly.
  @Test
  func whatIsDrawnSlowlyIsOnlyForTheChat() {
    for (letter, count) in [("😀", 500), ("👍🏽", 166), ("🇺🇦", 166), ("கொ", 500), ("e\u{301}", 500)] {
      func command(_ count: Int) -> [String]? { box("Bash", ["command": String(repeating: letter, count: count)]) }
      #expect(command(count) != nil && command(count + 1) == nil, "\(letter)")
    }
    // Of all its lines together.
    #expect(box("Bash", ["command": Array(repeating: String(repeating: "😀", count: 100), count: 6).joined(separator: "\n")]) == nil)
    for text in ["слово ", "界", "→", "┼"] { #expect(box("Bash", ["command": String(repeating: text, count: 3_000)]) != nil, "\(text)") }
  }

  /// They would turn the order in which a command is drawn.
  @Test
  func rightToLeftIsOnlyForTheChat() {
    for letter in ["א", "ع", "\u{0660}", "\u{FB1D}", "\u{FDFA}", "\u{FE8D}", "\u{10800}", "\u{1E900}"] {
      #expect(box("Bash", ["command": "rm \(letter)"]) == nil)
      #expect(box("Bash", ["command": "rm a.txt", "description": letter]) == nil)
      #expect(box("mcp__x__y", ["a": [letter]]) == nil)
    }
  }

  /// Why a command runs is said above the box, but only what has room there and hides nothing.
  @Test
  func aReasonStandsAboveOrInTheBox() {
    func ask(_ reason: String) -> Ask { Ask(tool: "Bash", input: ["command": "ls", "description": reason]) }
    let short = String(repeating: "a", count: 100)
    #expect(Ask.reasonAbove(ask(short).prompt) == short && marked(ask(short)) == ["ls"])
    for (reason, shown) in [
      (short + "a", ["description: " + short + "a"]), ("one\ntwo", ["description: one", "  two"]),
      ("a\u{200B}b", ["description: a⟨U+200B⟩b"]), (String(repeating: "e\u{301}", count: 51), ["description: " + String(repeating: "e\u{301}", count: 51)]),
    ] {
      #expect(Ask.reasonAbove(ask(reason).prompt) == nil && marked(ask(reason)) == ["ls"] + shown)
    }
  }

  /// What the hook asks, by its own bytes.
  func ask(_ input: String, of tool: String = "mcp__x__y", more: String = "") -> Ask? {
    let body = #"{"hook_event_name":"PermissionRequest","session_id":"\#(ChatBookTests.id)","cwd":"/a","tool_name":"\#(tool)","#
      + #""tool_input":\#(input)\#(more)}"#
    let request = HTTPRequest(method: "POST", path: "/hook", headers: [:], body: Data(body.utf8))
    guard case let .hook(.asks(ask, _))? = Message(request, from: Speaker([:], program: nil), at: .now)?.event else { return nil }
    return ask
  }

  /// Swift takes a `K` and the sign for kelvin for one letter: the box would say nothing of one of the two, and an answer to a
  /// question would go back without it.
  @Test
  func twoKeysThatPassForOneAreOnlyForTheChat() {
    func question(_ more: String) -> Ask? {
      ask(#"{"questions":[{"question":"Which?","options":[{"label":"a"},{"label":"b"}]}]\#(more)}"#, of: "AskUserQuestion")
    }
    #expect(question("")?.request != nil && question(#","Kind":1,"\u212aind":2"#)?.request == nil)
    for input in [
      #"{"issueKey":"PROD-1","issue\#u{212A}ey":"TEST-1"}"#, #"{"issue\u212aey":"TEST-1","issueKey":"PROD-1"}"#,
      #"{"caf\#u{E9}":1,"cafe\#u{301}":2}"#, #"{"a":[1,{"b":{"issueKey":"PROD-1","issue\u212aey":"TEST-1"}}]}"#,
    ] {
      #expect(ask(input)?.request != nil && ask(input).flatMap(marked) == nil, "\(input)")
    }
    for input in ["{}", #"{"issue\u212aey":"PROD-1","ключ":[{"café":1},{"café":1}]}"#] { #expect(ask(input).flatMap(marked) != nil, "\(input)") }
  }

  /// To refuse is always safe: nobody has to have read what he refuses.
  @Test
  func whatCantBeAllowedCanBeRefused() {
    let long = Ask(tool: "Bash", input: ["command": String(repeating: "x", count: 20_001)])
    let elsewhere = Ask(tool: "Bash", input: ["command": "touch out/a"], suggestions: [["directories": ["/b"]]])
    let file = Ask(tool: "Read", input: ["file_path": "/a/../b"]), plan = Ask(tool: "ExitPlanMode", input: ["plan": "1. Look"])
    for ask in [long, elsewhere, file, plan, Ask(tool: "ExitPlanMode", input: ["command": "ls"])] {
      // Nor is there a file to look at first.
      #expect(ask.request != nil && ask.request?.lines == nil && ask.path == nil, "\(ask.prompt)")
      #expect(ask.answer(.allow) == nil && ask.answer(.answers([Answer(options: [0])])) == nil && ask.answer(.answers([])) == nil)
      #expect(ask.answer(.deny)?.contains(#""behavior":"deny""#) == true)
    }
    #expect(Ask(.form(server: "github", message: nil, isSignIn: true)).request == nil)
  }

  /// As the app's own "Reject" does: Claude stands still, still in plan mode.
  @Test
  func aRefusedPlanStopsClaude() {
    let plan = Ask(tool: "ExitPlanMode", input: ["plan": "1. Look"])
    #expect(plan.prompt == .plan("1. Look"))
    #expect(plan.answer(.deny) == #"{"hookSpecificOutput":{"decision":{"behavior":"deny","interrupt":true,"message":"The user refused this. "#
      + #"Don't try another way to do it; ask what they want instead."},"hookEventName":"PermissionRequest"}}"#)
  }

  @Test
  func whichQuestionsFit() {
    let red = ["label": "Red"]
    #expect(questions([question()]) == [.init(title: "Which color?", options: [.init(title: "Red", text: "warm"), .init(title: "Blue")])])
    #expect(questions([question { $0["multiSelect"] = true }])?.map(\.takesSeveral) == [true])
    #expect(questions([question { $0["options"] = Array(repeating: red, count: 4) }])?.first?.options.count == 4)
    for count in [0, 1, 5] { #expect(questions([question { $0["options"] = Array(repeating: red, count: count) }]) == nil) }
    #expect(questions([question { $0["options"] = [red, ["description": "cold"]] }]) == nil)
    let four = ["Size?", "Color?", "Shape?", "Price?"]
    #expect(questions(four.map { text in question { $0["question"] = text } })?.map(\.title) == four)
    #expect(questions((four + ["Name?"]).map { text in question { $0["question"] = text } }) == nil)
    #expect(questions([]) == nil)
    // All of them or none; and by its words Claude Code knows which one is answered.
    #expect(questions([question { $0["question"] = "Size?" }, question { $0["question"] = "One\nof two?" }]) == nil)
    #expect(questions([question(), question()]) == nil)
  }

  /// What an answer would look like, as Claude drew it.
  @Test
  func aPreviewStandsThereLineByLine() {
    func sample(_ preview: Any) -> [String]? {
      questions([question { $0["options"] = [["label": "a", "preview": preview], ["label": "b"]] }])?.first?.options.first?.sample
    }
    #expect(sample("┌──┐\n│  │\n\n└──┘") == ["┌──┐", "│  │", "", "└──┘"] && sample("a\u{200B}b") == ["a⟨U+200B⟩b"])
    #expect(sample("") == [] && sample(7) == [] && questions([question()])?.first?.options.first?.sample == [])
    #expect(sample("\u{5D0}") == nil && sample(Array(repeating: "x", count: 201).joined(separator: "\n")) == nil)
  }

  /// What the card can't show whole and plain: of the question, and of an answer that a click would send.
  static let notPlain = [
    "", "   ", "Run the tests?\nAnd push", "a\r\nb", "a\u{2028}b", "a\u{200B}b", "a\u{202E}b", "\u{5D0}", "\u{627}?", "a\u{0}b",
  ]

  @Test(arguments: notPlain + [String(repeating: "x", count: 601)])
  func aQuestionThatIsntPlainIsOnlyForTheChat(text: String) {
    let ask = Ask(tool: "AskUserQuestion", input: ["questions": [question { $0["question"] = text }]])
    #expect(ask.request == nil && ask.answer(.answers([Answer(options: [0])])) == nil)
  }

  @Test(arguments: notPlain + [String(repeating: "x", count: 61), "Yes, run them" + String(repeating: " ", count: 185) + "and push"])
  func anAnswerThatIsntPlainIsOnlyForTheChat(label: String) {
    func isAsked(_ options: [[String: Any]]) -> Bool {
      Ask(tool: "AskUserQuestion", input: ["questions": [question { $0["options"] = options }]]).request != nil
    }
    #expect(isAsked([["label": "a"], ["label": "b"]]) && !isAsked([["label": "a"], ["label": label]]))
    // Those that Claude proposes at the end of an answer go the same way, and so does what they answer.
    func proposed(_ title: String, _ answers: [String]) -> [String]? {
      let question: [String: Any] = ["number": 1, "title": title, "answers": answers]
      guard case let .mod(.ends(turn))? = ChatBookTests.mod("end", ["reason": "answer", "question": question])?.event else { return nil }
      return turn.question?.answers
    }
    #expect(proposed("Push?", ["Yes", "No", label]) == ["Yes", "No"] && proposed("Push?", ["Yes", label]) == [])
    #expect(proposed(label.count > 60 ? label + String(repeating: "x", count: 540) : label, ["Yes"]) ?? [] == [])
  }

  /// As long as his own are, letter for letter. What an answer means may have lines, and what hides in it is written out.
  @Test
  func aLongQuestionIsShownWhole() {
    let (text, label) = (String(repeating: "Чому? ", count: 100), String(repeating: "Ї", count: 60))
    let meaning = String(String(repeating: "Довге пояснення. ", count: 40).prefix(600))
    func ask(_ meaning: String) -> Ask {
      let options = [["label": label, "description": meaning], ["label": "No", "description": ""]]
      return Ask(tool: "AskUserQuestion", input: ["questions": [question { ($0["question"], $0["options"]) = (text, options) }]])
    }
    #expect(text.count == 600 && ask(meaning).prompt == .question(text, count: 1))
    #expect(ask(meaning).request?.questions.first?.options == [.init(title: label, text: meaning), .init(title: "No")])
    #expect(ask("a\n\u{202E}b").request?.questions.first?.options.first?.text == "a\n⟨U+202E⟩b")
    // The end of a longer one may be out of sight as he clicks.
    #expect(ask(meaning + "x").request == nil && ask("\u{5D0}").request == nil)
  }

  // MARK: - What goes back

  /// Letter by letter: never a rule for later, never a changed command.
  @Test
  func onlyThisOneCall() {
    let ask = Ask(tool: "Bash", input: ["command": "git push"])
    #expect(ask.answer(.allow) == #"{"hookSpecificOutput":{"decision":{"behavior":"allow"},"hookEventName":"PermissionRequest"}}"#)
    #expect(ask.answer(.deny) == #"{"hookSpecificOutput":{"decision":{"behavior":"deny","message":"The user refused this. "#
      + #"Don't try another way to do it; ask what they want instead."},"hookEventName":"PermissionRequest"}}"#)
    #expect(ask.answer(.answers([Answer(options: [0])])) == nil)
  }

  /// The label as Claude wrote it, in the question's own input.
  @Test
  func anOptionGoesBackWithItsQuestion() {
    let ask = Ask(tool: "AskUserQuestion", input: ["questions": [question()], "metadata": ["source": "x"]])
    #expect(ask.answer(.answers([Answer(options: [1])])) == #"{"hookSpecificOutput":{"decision":{"behavior":"allow","updatedInput":"#
      + #"{"answers":{"Which color?":"Blue"},"metadata":{"source":"x"},"questions":[{"header":"Color","multiSelect":false,"#
      + #""options":[{"description":"warm","label":"Red"},{"label":"Blue"}],"question":"Which color?"}]}},"#
      + #""hookEventName":"PermissionRequest"}}"#)
    // Nothing, two of a question that takes one, one it doesn't have, and one too many.
    for answers in [[Answer()], [Answer(options: [0, 1])], [Answer(options: [2])], [Answer(options: [-1])], [Answer(options: [0]), Answer(options: [0])], []] {
      #expect(ask.answer(.answers(answers)) == nil)
    }
    #expect(ask.answer(.allow) == nil && ask.answer(.deny) == nil)
  }

  /// All answers at once, each by its question's words: of one that takes several a list, his own words the last of it.
  @Test
  func severalAnswersGoBackTogether() throws {
    func several(_ question: inout [String: Any]) { (question["question"], question["multiSelect"]) = ("Which sizes?", true) }
    let ask = Ask(tool: "AskUserQuestion", input: ["questions": [question(), question(several)]])
    func answers(_ last: Answer) throws -> String? {
      let answer = try #require(ask.answer(.answers([Answer(options: [1]), last])))
      return answer.firstMatch(of: /"answers":({.*?}),/).map { String($0.1) }
    }
    #expect(try answers(Answer(options: [0, 1])) == #"{"Which color?":"Blue","Which sizes?":["Red","Blue"]}"#)
    #expect(try answers(Answer(options: [1], words: "or pink")) == #"{"Which color?":"Blue","Which sizes?":["Blue","or pink"]}"#)
    #expect(try answers(Answer(words: "Pink")) == #"{"Which color?":"Blue","Which sizes?":["Pink"]}"#)
    // One stays unanswered: then the chat would go on without it.
    #expect(ask.answer(.answers([Answer(options: [1]), Answer()])) == nil && ask.answer(.answers([Answer(options: [1])])) == nil)
  }

  /// As the app sends what he writes there: in the place of an option's label, and nowhere else.
  @Test
  func hisWordsGoBackWithTheQuestion() {
    let ask = Ask(tool: "AskUserQuestion", input: ["questions": [question()]])
    #expect(ask.answer(.answers([Answer(words: "Green, \"darker\"\n/clear")])) == #"{"hookSpecificOutput":{"decision":{"behavior":"allow","updatedInput":"#
      + #"{"answers":{"Which color?":"Green, \"darker\"\n/clear"},"questions":[{"header":"Color","multiSelect":false,"#
      + #""options":[{"description":"warm","label":"Red"},{"label":"Blue"}],"question":"Which color?"}]}},"#
      + #""hookEventName":"PermissionRequest"}}"#)
    #expect(ask.answer(.answers([Answer(options: [0], words: "Green")])) == nil)
    #expect(Ask(tool: "Bash", input: ["command": "git push"]).answer(.answers([Answer(words: "allow")])) == nil)
  }
}
