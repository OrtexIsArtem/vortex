// Vortex's part in a chat of Claude Code: it tells Vortex, on this Mac only, what the chat does, and sends the answer
// given at the notch as the person's own message. It changes nothing Claude reads, permits nothing and holds nothing up.
const TELL = '__TELL__'
const LISTEN = '__LISTEN__'
const BOX = 'mcp__ccd_turn__wrap_up'
const START = 'mcp__ccd_session__start_session'
const PERSON = ['composer', 'bridge', 'sdk']

let told = Promise.resolve()
let box = null
/** What Claude suggests in this turn to do in a chat of its own: the app shows it, and nobody waits for an answer. */
let tasks = []
/** The numbers of those that can still be answered. */
let offered = new Set()
/** Each question and each task has one of its own, so that no answer passes for another's. */
let number = 0
let question = null
let isListening = false
let isWorking = false
let isWaiting = false
/** How many of the things that the app may be asking about take long now. */
let slow = 0
/** The sites this chat has opened: the app asks about each once. */
const sites = new Set()

/**
 * A small program each time, as the hooks do it: the chat's next turn would wait for a request of the mod's own, and so
 * for a Vortex that hangs. The words go by its input, as anyone on this Mac can read the arguments of a program. None
 * for a script, whose words nobody hears.
 */
async function* run($, line, event = '', input = '') {
  const env = await $.process.hookEnv()
  if (env.CLAUDE_CODE_SESSION_ATTENDED !== '0') yield* $.process.spawn({ argv: ['/bin/sh', '-c', line, event], env, input })
}

const chat = async $ => ({ session_id: await $.session.id(), cwd: await $.session.root() })

/**
 * One after another, so that Vortex hears things in their order. Nothing here waits for them, so they are patient: one that
 * stands still for a while, on a Mac out of memory, still hears that a wait is over. Whose words they are is asked at once:
 * as their turn comes the person may have cleared the chat.
 */
function tell($, event, body = {}) {
  told = Promise.all([chat($), told]).then(async ([chat]) => {
    for await (const _ of run($, TELL, event, JSON.stringify({ ...chat, ...body })));
  }).catch(() => {})
}

/** The site an address leads to; none for this Mac's own, for "back" and "forward". */
function site(url) {
  const host = /^(?:https?:\/\/)?(?:[^\s/\\?#]*@)?([^\s/\\?#:@.]+(?:\.[^\s/\\?#:@.]+)+)/i.exec(url)?.[1].toLowerCase()
  return host === undefined || /\.localhost$|^[\d.]+$/.test(host) ? undefined : host
}

/** The app tells nobody that it asks the person: only the time shows it. `what` is told once this has taken so long. */
async function watch($, e, next, patience, what) {
  let isTold = false
  const wait = what && $.clock.after(patience, () => {
    isTold = true
    slow += 1
    tell($, 'slow', what)
  })
  try {
    return await next(e)
  } finally {
    wait?.cancel()
    if (isTold && --slow === 0) tell($, 'slow')
  }
}

const isDone = result => result?.result !== undefined && !result.isError

/** The end of a text; half a character at the cut would make the whole message unreadable. */
const end = text => String(text).slice(-2000).replace(/^[\udc00-\udfff]/, '')

/** Waits for the answers, in a small program too. */
async function listen($) {
  if (isListening) return
  isListening = true
  try {
    let text = ''
    for await (const piece of run($, LISTEN)) {
      if (piece.stream !== 'stdout') continue
      text += piece.text
      const lines = text.split('\n')
      text = lines.pop()
      for (const line of lines) await answer($, line)
    }
  } catch {}
  isListening = false
}

/**
 * An answer names the chat and what it answers: its last turn, as after a later one Vortex would answer something it hasn't
 * seen, or a task. It is one of Claude's own, by its number, or what the person has written.
 */
async function answer($, line) {
  let click
  try { click = JSON.parse(line) } catch { return }
  let isSent = false
  try {
    // The person may have cleared the chat. And during a turn Claude Code says it only at the end, whatever he has written by
    // then: a task can wait for that, a question can't.
    const isHere = click?.chat === await $.session.id()
    const isAsked = isHere && (offered.delete(click.question) || click.question === question?.number && !isWorking)
    const text = isAsked ? click.text ?? question?.answers[click.answer] : undefined
    if (text !== undefined) {
      question = null
      const said = $.prompt.submit({ text, asUser: true }).then(prompt => prompt.drop === undefined, () => false)
      isSent = isWorking || await said
    }
  } catch {}
  tell($, 'answered', { question: click?.question, isSent })
}

export function register(on) {
  on('session.start', async ($, e, next) => {
    const result = await next(e)
    listen($)
    return result
  })
  on('prompt.submit', ($, e, next) => {
    if (PERSON.includes(e.origin?.kind)) {
      question = null
      offered.clear()
      tell($, 'wrote')
    }
    return next(e)
  })
  on('turn.start', ($, e, next) => {
    if (e.agentId === undefined) {
      box = null
      tasks = []
      isWorking = true
      tell($, 'turn')
    }
    return next(e)
  })
  // By its name: a hook on every tool keeps web pages and searches from moving to the background.
  on('tool.call', { tool: BOX }, ($, e, next) => {
    if (e.agentId === undefined) box = { ask: e.ask, recap: e.recap, blocked: e.blocked, actions: e.actions }
    return next(e)
  })
  // Whether Claude may open a site. A batch does other things too.
  on('tool.call', {
    tool: ['mcp__Claude_Browser__navigate', 'mcp__Claude_Browser__preview_start', 'mcp__Claude_Browser__browser_batch'],
  }, async ($, e, next) => {
    const opens = (e.actions ?? [{ name: 'navigate', input: e }])
      .filter(action => action.name === 'navigate').map(action => site(action.input?.url)).filter(Boolean)
    const asked = opens.find(name => !sites.has(name))
    const result = await watch($, e, next, e.actions ? 40_000 : 10_000, asked && { site: asked })
    if (isDone(result)) opens.forEach(name => sites.add(name))
    return result
  })
  // Whether the person trusts the folder of a new chat, or wants one for a task at all. Unasked it takes no time.
  on('tool.call', { tool: START }, async ($, e, next) => {
    const result = await watch($, e, next, 3_000, e.cwd ? { folder: e.cwd } : { task: e.title })
    if (e.initiation === 'own_initiative' && isDone(result)) tasks.push({ number: ++number, title: e.title, prompt: e.prompt })
    return result
  })
  // As a wait begins and as it ends; nobody asks for the rest.
  on('session.state', ($, e, next) => {
    const waits = e.status === 'waiting'
    if (waits || isWaiting) tell($, 'state', { status: e.status, waitingFor: e.waitingFor, at: Date.now() })
    isWaiting = waits
    return next(e)
  })
  on('session.measure', ($, e, next) => {
    tell($, 'measure', { rateLimits: e.rateLimits, context: e.context })
    return next(e)
  })
  on('turn.complete', async ($, e, next) => {
    const result = await next(e)
    if (e.agentId === undefined) {
      isWorking = false
      const answers = (box?.actions ?? []).filter(action => !action.action && action.label).map(action => action.label)
      if (e.reason === 'aborted') question = null
      const isAsked = e.reason === 'answer' && Boolean(box?.ask)
      // What was asked before still stands, unless this turn asks something: it goes by the new number too.
      if (e.reason === 'answer') question = { number: ++number, answers: isAsked ? answers : question?.answers ?? [] }
      const isSuggested = e.reason === 'answer' && tasks.length > 0
      if (isSuggested) offered = new Set(tasks.map(task => task.number))
      let agents = 0
      try { agents = (await $.agent.list()).filter(agent => ['pending', 'running'].includes(agent.status)).length } catch {}
      tell($, 'end', {
        reason: e.reason, number: question?.number, agents, recap: box?.recap, text: end(result?.text ?? e.answer ?? ''),
        question: isAsked ? { number, title: box.ask, answers, isBlocking: box.blocked === true } : undefined,
        tasks: isSuggested ? tasks : undefined,
      })
      listen($)
    }
    return result
  })
}
