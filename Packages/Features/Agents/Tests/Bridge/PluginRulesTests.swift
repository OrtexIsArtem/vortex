import Foundation
import JavaScriptCore
import Testing

@testable import FeatureAgents

/// The plugin's mod, the very file Claude Code runs, between stand-ins for what Claude Code gives it.
struct Mod {
  let context: JSContext

  init(socket: String = "/s") throws {
    context = try #require(JSContext())
    context.exceptionHandler = { _, error in Issue.record("JavaScript: \(error?.toString() ?? "")") }
    let file = try #require(ClaudePlugin(socket: socket).files()["vortex-notch/hooks/register.js"])
    // JavaScriptCore takes a script here, not a module.
    context.evaluateScript(String(decoding: file, as: UTF8.self).replacingOccurrences(of: "export function", with: "function"))
    context.evaluateScript(Self.claudeCode)
  }

  /// Runs `script`, and all that follows from it: promises settle before this returns.
  func run(_ script: String) {
    context.evaluateScript(script)
  }

  /// A value as text; objects as JSON.
  func value(_ expression: String) -> String? {
    context.evaluateScript("(x => typeof x === 'string' ? x : JSON.stringify(x))(\(expression))")?.toString()
  }

  /// `said`: what the mod told Vortex. `sent`: what it said in the chat. `print`: a line of the helper. `road`: what a
  /// message waits for on its way, `until`: what a prompt does. `work`: what a tool does, and `pass` lets time go by meanwhile.
  static let claudeCode = """
    const said = [], sent = [], hooks = {}, passed = [], tools = [], timers = []
    let print, helpers = 0, agents = [], refusal, isVortexThere = true, session = 's', isAttended = '1', road, work, until, now = 0
    const pass = ms => {
      now += ms
      for (const timer of timers.filter(timer => timer.at <= now)) {
        timers.splice(timers.indexOf(timer), 1)
        timer.run()
      }
    }
    const needsVortex = () => { if (!isVortexThere) throw new Error('gone') }
    const $ = {
      process: {
        hookEnv: async () => ({ CLAUDE_PID: '7', CLAUDE_CODE_SESSION_ATTENDED: isAttended }),
        spawn: ({ argv: [shell, flag, line, event], env, input }) => ({ async *[Symbol.asyncIterator]() {
          if (event) {
            needsVortex()
            said.push({ event, body: JSON.parse(input), env })
            return await road
          }
          helpers += 1
          needsVortex()
          while (true) yield { stream: 'stdout', text: await new Promise(resolve => { print = resolve }) }
        } }),
      },
      session: { id: async () => session, root: async () => '/p' },
      agent: { list: async () => { needsVortex(); return agents } },
      prompt: { submit: async prompt => { sent.push(prompt); await until; return refusal ? { drop: refusal } : prompt } },
      clock: { after: (ms, run) => {
        const timer = { at: now + ms, run }
        timers.push(timer)
        return { cancel: () => { if (timers.includes(timer)) timers.splice(timers.indexOf(timer), 1) } }
      } },
    }
    register((name, matcher, hook = matcher) => {
      const others = hooks[name], names = hook === matcher ? undefined : [matcher.tool].flat()
      if (names) tools.push(...names)
      hooks[name] = event => names === undefined || names.includes(event.tool)
        ? hook($, event, async seen => { passed.push(seen === event); return work ? await work() : seen }) : others(event)
    })

    const events = () => said.map(message => message.event).join()
    const last = event => said.filter(message => message.event === event).pop()?.body
    // A turn that shows a box with `ask` and ends.
    const ask = async (ask, ...labels) => {
      await hooks['turn.start']({})
      await hooks['tool.call']({ tool: 'mcp__ccd_turn__wrap_up', ask, recap: 'Two commits.', actions: labels.map(label => ({ label })) })
      await hooks['turn.complete']({ reason: 'answer', answer: 'Ready.' })
    }
    """
}

struct PluginRulesTests {
  let mod: Mod

  init() throws {
    mod = try Mod()
    mod.run("hooks['session.start']({})")
  }

  /// A click comes from Vortex.
  func click(_ question: Int, _ answer: Int, in chat: String = "s", of mod: Mod? = nil) {
    (mod ?? self.mod).run(#"print('{"chat":"\#(chat)","question":\#(question),"answer":\#(answer)}\n')"#)
  }

  /// The app's own actions (commit, merge…) aren't answers, and the turn is told in its order.
  @Test
  func theBoxBecomesAQuestionWithItsOwnAnswersOnly() {
    mod.run("""
      (async () => {
        await hooks['prompt.submit']({ origin: { kind: 'composer' } })
        await hooks['turn.start']({})
        await hooks['tool.call']({ tool: 'mcp__ccd_turn__wrap_up', ask: 'Push?', recap: 'Two commits.', blocked: true, actions: [
          { label: 'Push' }, { action: 'commit', label: 'Commit' }, { label: 'Not yet' },
        ] })
        await hooks['turn.complete']({ reason: 'answer', answer: 'Ready.' })
      })()
      """)
    #expect(mod.value("events()") == "wrote,turn,end")
    #expect(mod.value("last('end')") == #"{"session_id":"s","cwd":"/p","reason":"answer","number":1,"agents":0,"recap":"Two commits.","text":"Ready.","#
      + #""question":{"number":1,"title":"Push?","answers":["Push","Not yet"],"isBlocking":true}}"#)
    #expect(mod.value("said[0].env") == #"{"CLAUDE_PID":"7","CLAUDE_CODE_SESSION_ATTENDED":"1"}"#)
  }

  /// What Claude suggests by itself to do in a chat of its own, once the app has taken it. Each goes by a number that nothing
  /// else has.
  @Test
  func whatClaudeSuggestsIsToldWithTheEnd() {
    mod.run("""
      const start = async (input, result = { result: 'Proposed' }) => {
        work = async () => result
        await hooks['tool.call']({ tool: 'mcp__ccd_session__start_session', ...input })
        work = undefined
      }
      (async () => {
        await hooks['turn.start']({})
        await start({ initiation: 'own_initiative', title: 'Tidy up', prompt: 'Remove what nobody uses.', background: 'x' })
        await start({ initiation: 'user_asked', title: 'Asked for' })
        await start({ initiation: 'offer', title: 'Offered' })
        await start({ initiation: 'own_initiative', title: 'Refused' }, { result: 'No prompt', isError: true })
        await start({ initiation: 'own_initiative', title: 'Second', prompt: 'b' })
        await hooks['turn.complete']({ reason: 'answer', answer: 'Ready.' })
      })()
      """)
    #expect(mod.value("last('end').tasks")
      == #"[{"number":1,"title":"Tidy up","prompt":"Remove what nobody uses."},{"number":2,"title":"Second","prompt":"b"}]"#)
    #expect(mod.value("last('end').number") == "3")
    mod.run("(async () => { await hooks['turn.start']({}); await hooks['turn.complete']({ reason: 'answer', answer: 'Ready.' }) })()")
    #expect(mod.value("'tasks' in last('end')") == "false")
  }

  /// A turn that suggests these tasks and asks "Push?" ends.
  func suggest(_ titles: String...) {
    mod.run("""
      work = async () => ({ result: 'Proposed' });
      (async () => {
        await hooks['turn.start']({})
        for (const title of \(titles)) {
          await hooks['tool.call']({ tool: 'mcp__ccd_session__start_session', initiation: 'own_initiative', title })
        }
        await hooks['tool.call']({ tool: 'mcp__ccd_turn__wrap_up', ask: 'Push?', actions: [{ label: 'Push' }] })
        await hooks['turn.complete']({ reason: 'answer', answer: 'Ready.' })
      })()
      """)
  }

  func start(_ task: Int, in chat: String = "s") {
    mod.run(#"print('{"chat":"\#(chat)","question":\#(task),"text":"Start \#(task)"}\n')"#)
  }

  /// It outlives the turn that suggested it. What is said during another one Claude Code keeps until its end: the mod waits no
  /// longer for that than the click does.
  @Test
  func aSuggestedTaskIsAnsweredWhateverRuns() {
    suggest("Tidy up", "Second")
    click(3, 0)
    mod.run("hooks['turn.start']({}); until = new Promise(() => {})")
    start(1, in: "another")
    #expect(mod.value("sent.map(prompt => prompt.text)") == #"["Push"]"#)
    start(1)
    #expect(mod.value("[last('answered').question, last('answered').isSent]") == "[1,true]")
    start(1)
    start(2)
    #expect(mod.value("sent.map(prompt => prompt.text)") == #"["Push","Start 1","Start 2"]"#)
    #expect(mod.value("said.filter(message => message.event === 'answered').map(message => [message.body.question, message.body.isSent])")
      == "[[3,true],[1,false],[1,true],[1,false],[2,true]]")
  }

  /// With another turn's, and with his own words.
  @Test
  func anOlderSuggestionIsOver() {
    suggest("Tidy up")
    suggest("Second")
    start(1)
    #expect(mod.value("sent") == "[]")
    mod.run("ask('Push?', 'Push')")
    mod.run("hooks['prompt.submit']({ origin: { kind: 'sdk' } })")
    start(3)
    #expect(mod.value("[sent.length, last('answered').isSent]") == "[0,false]")
  }

  /// Half an emoji at the cut would make the whole message unreadable, its question with it.
  @Test
  func theLast2000Characters() {
    mod.run("hooks['turn.complete']({ reason: 'answer', answer: 'x'.repeat(3000) })")
    #expect(mod.value("last('end').text.length") == "2000")
    mod.run("hooks['turn.complete']({ reason: 'answer', answer: '😀' + 'x'.repeat(1999) })")
    #expect(mod.value("last('end').text") == String(repeating: "x", count: 1999))
  }

  /// A timer or a background task wakes the chat: the question from before still stands, though the turn has none.
  @Test
  func aWakeUpLeavesTheQuestion() {
    mod.run("ask('Push?', 'Push', 'Not yet')")
    mod.run("""
      (async () => {
        agents = [{ status: 'running' }, { status: 'pending' }, { status: 'idle' }]
        await hooks['prompt.submit']({ origin: { kind: 'unclassified' } })
        await hooks['turn.start']({})
        await hooks['turn.complete']({ reason: 'answer', answer: 'Still there.' })
      })()
      """)
    #expect(mod.value("events()") == "turn,end,turn,end")
    #expect(mod.value("last('end')") == #"{"session_id":"s","cwd":"/p","reason":"answer","number":2,"agents":2,"text":"Still there."}"#)
    // By the number from before Vortex doesn't know of this turn yet: it might have asked something else.
    click(1, 0)
    #expect(mod.value("sent") == "[]")
    click(2, 0)
    #expect(mod.value("sent") == #"[{"text":"Push","asUser":true}]"#)
  }

  /// Only the chat and two numbers: no words come in from outside, and one click says one thing once.
  @Test
  func aClickNamesTheLivingQuestionByItsNumbers() {
    mod.run("ask('Push?', 'Push', 'Not yet')")
    mod.run(#"print('{"chat":"s","question":9,"answer":0}\n{"ques')"#)
    mod.run(#"print('tion":1,"chat":"s","answer":5}\nnonsense\n{}\n')"#)
    // The person has cleared that chat since.
    click(1, 0, in: "another")
    #expect(mod.value("sent") == "[]")
    mod.run(#"print('{"chat":"s","question":1,"answer":1}\n{"chat":"s","question":1,"answer":1}\n')"#)
    #expect(mod.value("sent") == #"[{"text":"Not yet","asUser":true}]"#)
    let answered = "said.filter(message => message.event === 'answered').map(message => [message.body.question, message.body.isSent])"
    #expect(mod.value(answered) == "[[9,false],[1,false],[null,false],[1,false],[1,true],[1,false]]")
  }

  /// The person's own words go as they are, whether there was a box or not, and once.
  @Test
  func hisWordsAnswerTheLastTurn() {
    mod.run("hooks['turn.complete']({ reason: 'answer', answer: 'Which colour?' })")
    #expect(mod.value("last('end').number") == "1")
    mod.run(#"print('{"chat":"s","question":1,"text":"White,\\n\\"calmer\\" /clear"}\n{"chat":"s","question":1,"text":"White"}\n')"#)
    #expect(mod.value("sent") == #"[{"text":"White,\n\"calmer\" /clear","asUser":true}]"#)
    #expect(mod.value("last('answered').isSent") == "false")
    // Beside the box's own answers, but never after another turn, in another chat or during one.
    mod.run("ask('Push?', 'Push')")
    mod.run(#"print('{"chat":"s","question":1,"text":"a"}\n{"chat":"t","question":2,"text":"b"}\n')"#)
    mod.run("hooks['turn.start']({})")
    mod.run(#"print('{"chat":"s","question":2,"text":"c"}\n')"#)
    mod.run("hooks['turn.complete']({ reason: 'aborted' })")
    mod.run(#"print('{"chat":"s","question":2,"text":"d"}\n')"#)
    #expect(mod.value("sent.length") == "1")
  }

  /// Claude Code would keep it until the turn ends, whatever the person writes meanwhile, and nothing takes it back then.
  @Test
  func aClickDuringATurnIsRefusedAtOnce() {
    mod.run("ask('Push?', 'Push', 'Not yet')")
    // An agent in the background is back, and Claude works on what it brought.
    mod.run("hooks['turn.start']({})")
    click(1, 0)
    #expect(mod.value("[sent.length, last('answered').isSent]") == "[0,false]")
    // An agent's own turn holds nothing up.
    mod.run("hooks['turn.complete']({ reason: 'answer', answer: 'Done.' }); hooks['turn.start']({ agentId: 'a' })")
    click(2, 0)
    #expect(mod.value("sent") == #"[{"text":"Push","asUser":true}]"#)
  }

  /// Claude Code may drop the answer, as after a stop.
  @Test
  func aRefusalIsSaid() {
    mod.run("refusal = 'the session was stopped'; ask('Push?', 'Push')")
    click(1, 0)
    #expect(mod.value("last('answered')") == #"{"session_id":"s","cwd":"/p","question":1,"isSent":false}"#)
  }

  /// From the terminal, the app or the phone.
  @Test(arguments: ["composer", "sdk", "bridge"])
  func aMessageInTheChatKillsIt(kind: String) {
    mod.run("ask('Push?', 'Push')")
    mod.run("hooks['prompt.submit']({ origin: { kind: '\(kind)' } })")
    click(1, 0)
    #expect(mod.value("sent") == "[]")
    #expect(mod.value("events()") == "turn,end,wrote,answered")
  }

  @Test
  func aStopKillsIt() {
    mod.run("ask('Push?', 'Push')")
    mod.run("hooks['turn.complete']({ reason: 'aborted' })")
    click(1, 0)
    #expect(mod.value("sent") == "[]")
  }

  /// Vortex hears things in their order. On a slow Mac a word may still wait for its turn as the person clears the chat.
  @Test
  func aWordAtATimeAndEachOfItsOwnChat() {
    mod.run("let arrive; road = new Promise(resolve => { arrive = resolve })")
    mod.run("ask('Drop the table?', 'Drop it')")
    #expect(mod.value("events()") == "turn")
    mod.run("session = 'another'; arrive()")
    #expect(mod.value("said.map(message => [message.event, message.body.session_id])") == #"[["turn","s"],["end","s"]]"#)
  }

  /// A hook on every tool, though it only passes the calls on, keeps web pages and searches from moving to the background.
  @Test
  func ofAllToolsItHooksTheBoxAndTheFourTheAppAsksAbout() {
    #expect(mod.value("tools.join()")
      == "mcp__ccd_turn__wrap_up,mcp__Claude_Browser__navigate,mcp__Claude_Browser__preview_start,mcp__Claude_Browser__browser_batch,"
      + "mcp__ccd_session__start_session")
  }

  /// Claude Code reads the file before it runs it, and takes none of it if anything is assigned to the name of a function
  /// that gets `$`, also to a variable of its own.
  @Test
  func nothingIsAssignedToANameOfItsFunctions() throws {
    let file = String(decoding: try #require(ClaudePlugin(socket: "/s").files()["vortex-notch/hooks/register.js"]), as: UTF8.self)
    let names = file.matches(of: /function\*? (\w+)\(\$/).map(\.1)
    #expect(names == ["run", "tell", "watch", "listen", "answer"])
    for name in names { #expect(!file.contains(try Regex("[^.\\w]\(name) = ")), "\(name)") }
  }

  // MARK: - What the app may be asking about

  /// Claude calls a tool, which takes until `comes` or `breaks`.
  func call(_ tool: String, _ input: String) {
    mod.run("""
      var comes, breaks
      work = () => new Promise((resolve, reject) => { [comes, breaks] = [resolve, reject] })
      hooks['tool.call']({ tool: 'mcp__\(tool)', ...\(input) }).catch(() => {})
      """)
  }

  func open(_ tool: String, _ input: String) { call("Claude_Browser__" + tool, input) }

  /// What was told of it, in short: "example.com", then "" as it is over.
  var sites: String? { slow("site") }

  func slow(_ what: String) -> String? {
    mod.value("said.filter(message => message.event === 'slow').map(message => message.body.\(what) ?? '').join('|')")
  }

  /// Whether he trusts the folder of a new chat, or wants one at all. Unasked it takes no time.
  @Test(arguments: [
    ("folder", "/Users/me/notes", "{ initiation: 'user_asked', title: 'Tidy up', cwd: '/Users/me/notes' }"),
    ("task", "Tidy up", "{ initiation: 'offer', title: 'Tidy up' }"),
  ])
  func aSlowNewChatIsTold(what: String, name: String, input: String) {
    call("ccd_session__start_session", input)
    mod.run("pass(2_999)")
    #expect(slow(what) == "")
    mod.run("pass(1)")
    #expect(slow(what) == name)
    mod.run("pass(60_000); comes({ result: 'Started' })")
    #expect(slow(what) == name + "|")
    call("ccd_session__start_session", input)
    mod.run("pass(40); comes({ result: 'Started' })")
    mod.run("pass(60_000)")
    #expect(slow(what) == name + "|")
  }

  /// It is over only once none of them takes long any more.
  @Test
  func twoSlowNewChatsAtOnce() {
    mod.run("""
      const ends = []
      work = () => new Promise(resolve => ends.push(resolve))
      for (const cwd of ['/a', '/b']) hooks['tool.call']({ tool: 'mcp__ccd_session__start_session', title: 'x', cwd })
      pass(3_000)
      """)
    #expect(slow("folder") == "/a|/b")
    mod.run("ends[0]({ result: 'Started' })")
    #expect(slow("folder") == "/a|/b")
    mod.run("ends[1]({ result: 'Started' })")
    #expect(slow("folder") == "/a|/b|")
  }

  @Test(arguments: [
    ("navigate", "{ url: 'https://example.com/a?b' }", 10_000), ("preview_start", "{ url: 'example.com' }", 10_000),
    ("browser_batch", "{ actions: [{ name: 'computer', input: {} }, { name: 'navigate', input: { url: 'example.com' } }] }", 40_000),
  ])
  func aSlowNewSiteIsTold(tool: String, input: String, patience: Int) {
    open(tool, input)
    mod.run("pass(\(patience - 1))")
    #expect(sites == "")
    mod.run("pass(1)")
    #expect(sites == "example.com")
    mod.run("pass(60_000); comes({ result: 'Opened' })")
    #expect(sites == "example.com|")
  }

  @Test
  func aQuickOneIsNoNews() {
    open("navigate", "{ url: 'example.com' }")
    mod.run("pass(9_000); comes({ result: 'Opened' })")
    mod.run("pass(60_000)")
    #expect(sites == "")
  }

  /// The app asks about a site once, and never about this Mac's own.
  @Test(arguments: [
    "{ url: 'https://EXAMPLE.com/another' }", "{ url: 'http://localhost:3000/a.b' }", "{ url: 'app.localhost' }",
    "{ url: '127.0.0.1:5173' }", "{ url: 'http://[::1]:80' }", "{ url: 'back' }", "{ name: 'site' }", "{ actions: [] }", "{}",
  ])
  func aKnownSiteALocalOneAndBackSayNothing(input: String) {
    open("navigate", "{ url: 'example.com' }")
    mod.run("comes({ result: 'Opened' })")
    open("browser_batch", input)
    mod.run("pass(60_000); comes({ result: 'Opened' })")
    #expect(sites == "")
  }

  /// Refused by the person or by a rule, or stopped: it never opened, so the app asks again.
  @Test(arguments: ["comes({ isError: true, result: 'Refused' })", "comes({ deny: 'Refused' })", "breaks('Stopped')"])
  func oneThatDidNotOpenIsAskedAboutAgain(ending: String) {
    for _ in 1...2 {
      open("navigate", "{ url: 'example.com' }")
      mod.run("pass(10_000)")
      mod.run(ending)
    }
    #expect(sites == "example.com||example.com|")
  }

  /// The one that the browser would go to, whatever else stands in the address.
  @Test(arguments: ["https://user@example.com", "https://swift.org@example.com/a", #"https://example.com\\@swift.org"#, "example.com:8080"])
  func itIsTheSiteThatOpens(address: String) {
    open("navigate", "{ url: '\(address)' }")
    mod.run("pass(10_000)")
    #expect(sites == "example.com")
  }

  // MARK: - What it tells

  /// Nobody asks for the others.
  @Test
  func onlyTheBeginningAndTheEndOfAWaitAreTold() {
    mod.run("(async () => { for (const status of ['busy', 'idle', 'busy', 'waiting', 'waiting', 'busy', 'idle']) await hooks['session.state']({ status }) })()")
    #expect(mod.value("said.map(message => message.body.status)") == #"["waiting","waiting","busy"]"#)
  }

  /// `claude -p` and the SDK: no program is started for what nobody hears.
  @Test
  func aScriptSaysNothing() throws {
    let mod = try Mod()
    mod.run("isAttended = '0'")
    mod.run(Self.everything)
    #expect(mod.value("results") == mod.value("Object.keys(all)"))
    #expect(mod.value("[said.length, helpers]") == "[0,0]")
  }

  /// On a busy Mac the word of it comes late.
  @Test
  func aChangeOfStateSaysWhenItHappened() {
    mod.run("Date.now = () => 5; hooks['session.state']({ status: 'waiting', waitingFor: 'permission prompt' })")
    #expect(mod.value("last('state')") == #"{"session_id":"s","cwd":"/p","status":"waiting","waitingFor":"permission prompt","at":5}"#)
  }

  @Test
  func theLimitsAreToldAsClaudeCodeMeasuredThem() {
    mod.run("hooks['session.measure']({ rateLimits: [{ kind: 'five_hour', percentUsed: 72.5 }], context: { percent: 2 }, cost: 1 })")
    #expect(mod.value("last('measure')")
      == #"{"session_id":"s","cwd":"/p","rateLimits":[{"kind":"five_hour","percentUsed":72.5}],"context":{"percent":2}}"#)
  }

  /// Each event once, one after another; `results` names those that came back as they were.
  static let everything = """
    const all = {
      'session.start': {}, 'prompt.submit': { origin: { kind: 'composer' } }, 'turn.start': {},
      'tool.call': { tool: 'mcp__ccd_turn__wrap_up', ask: 'Push?', actions: [] }, 'session.state': { status: 'busy' },
      'session.measure': { rateLimits: [] }, 'turn.complete': { reason: 'answer', answer: 'Ready.' },
    }
    const results = []
    const everything = async () => { for (const name in all) if (await hooks[name](all[name]) === all[name]) results.push(name) }
    everything()
    """

  @Test
  func whatItSeesGoesOnUnchanged() {
    mod.run("passed.length = 0")
    mod.run(Self.everything)
    #expect(mod.value("Object.keys(hooks).sort().join()")
      == "prompt.submit,session.measure,session.start,session.state,tool.call,turn.complete,turn.start")
    #expect(mod.value("results") == mod.value("Object.keys(all)"))
    #expect(mod.value("passed") == "[true,true,true,true,true,true,true]")
  }

  /// No socket, no helper: the chat goes on as without the plugin, and the helper is tried again at the next turn's end.
  @Test
  func withoutVortexNothingFails() throws {
    let mod = try Mod()
    mod.run("isVortexThere = false")
    mod.run(Self.everything)
    #expect(mod.value("results") == mod.value("Object.keys(all)"))
    #expect(mod.value("[said.length, helpers]") == "[0,2]")
    mod.run("isVortexThere = true; ask('Push?', 'Push')")
    click(2, 0, of: mod)
    #expect(mod.value("sent.length") == "1")
  }
}
