// Vortex's part in a chat of Claude Code: it tells Vortex, on this Mac only, what the chat does, and sends the answer
// clicked at the notch as the person's own message. It changes nothing Claude reads, permits nothing and holds nothing up.
const TELL = '__TELL__'
const LISTEN = '__LISTEN__'
const BOX = 'mcp__ccd_turn__wrap_up'
const PERSON = ['composer', 'bridge', 'sdk']

let told = Promise.resolve()
let box = null
let number = 0
let question = null
let isListening = false
let isWorking = false
let isWaiting = false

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
 * One after another, so that Vortex hears things in their order. Whose words they are is asked at once: as their turn
 * comes the person may have cleared the chat.
 */
function tell($, event, body = {}) {
  told = Promise.all([chat($), told]).then(async ([chat]) => {
    for await (const _ of run($, TELL, event, JSON.stringify({ ...chat, ...body })));
  }).catch(() => {})
}

/** The end of a text; half a character at the cut would make the whole message unreadable. */
const end = text => String(text).slice(-2000).replace(/^[\udc00-\udfff]/, '')

/** Waits for the clicks, in a small program too. */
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

/** A click names the chat, its question and one of its own answers by their numbers: no words come in from outside. */
async function answer($, line) {
  let click
  try { click = JSON.parse(line) } catch { return }
  let isSent = false
  try {
    // The person may have cleared the chat. And during a turn Claude Code would say it only at the end, whatever he has
    // written by then.
    const isAsked = click?.chat === await $.session.id() && click.question === question?.number && !isWorking
    const text = isAsked ? question?.answers[click.answer] : undefined
    if (text !== undefined) {
      question = null
      isSent = (await $.prompt.submit({ text, asUser: true })).drop === undefined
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
      tell($, 'wrote')
    }
    return next(e)
  })
  on('turn.start', ($, e, next) => {
    if (e.agentId === undefined) {
      box = null
      isWorking = true
      tell($, 'turn')
    }
    return next(e)
  })
  // This tool alone: a hook on every tool keeps web pages and searches from moving to the background.
  on('tool.call', { tool: BOX }, ($, e, next) => {
    if (e.agentId === undefined) box = { ask: e.ask, recap: e.recap, blocked: e.blocked, actions: e.actions }
    return next(e)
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
      if (isAsked) question = { number: ++number, answers }
      let agents = 0
      try { agents = (await $.agent.list()).filter(agent => ['pending', 'running'].includes(agent.status)).length } catch {}
      tell($, 'end', {
        reason: e.reason, agents, recap: box?.recap, text: end(result?.text ?? e.answer ?? ''),
        question: isAsked ? { number, title: box.ask, answers, isBlocking: box.blocked === true } : undefined,
      })
      listen($)
    }
    return result
  })
}
