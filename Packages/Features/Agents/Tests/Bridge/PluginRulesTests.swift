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
  /// message waits for on its way.
  static let claudeCode = """
    const said = [], sent = [], hooks = {}, matchers = {}, passed = []
    let print, helpers = 0, agents = [], refusal, isVortexThere = true, session = 's', isAttended = '1', road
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
      prompt: { submit: async prompt => { sent.push(prompt); return refusal ? { drop: refusal } : prompt } },
    }
    register((name, matcher, hook = matcher) => {
      if (hook !== matcher) matchers[name] = matcher
      hooks[name] = event => hook($, event, async seen => { passed.push(seen === event); return seen })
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
    #expect(mod.value("last('end')") == #"{"session_id":"s","cwd":"/p","reason":"answer","agents":0,"recap":"Two commits.","text":"Ready.","#
      + #""question":{"number":1,"title":"Push?","answers":["Push","Not yet"],"isBlocking":true}}"#)
    #expect(mod.value("said[0].env") == #"{"CLAUDE_PID":"7","CLAUDE_CODE_SESSION_ATTENDED":"1"}"#)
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
    #expect(mod.value("last('end')") == #"{"session_id":"s","cwd":"/p","reason":"answer","agents":2,"text":"Still there."}"#)
    click(1, 0)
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
    click(1, 0)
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
  func ofAllToolsItHooksTheBoxAlone() {
    #expect(mod.value("matchers") == #"{"tool.call":{"tool":"mcp__ccd_turn__wrap_up"}}"#)
  }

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
