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

/**
 * One after another, so that Vortex hears things in their order, and with a small program each, as the hooks do it: the
 * chat's next turn would wait for a request of the mod's own, and so for a Vortex that hangs. The words go by its input,
 * as anyone on this Mac can read the arguments of a program.
 */
function tell($, event, body = {}) {
  told = told.then(async () => {
    try {
      const input = JSON.stringify({ session_id: await $.session.id(), cwd: await $.session.root(), ...body })
      const env = await $.process.hookEnv()
      for await (const _ of $.process.spawn({ argv: ['/bin/sh', '-c', TELL, event], env, input }));
    } catch {}
  })
}

/** The end of a text; half a character at the cut would make the whole message unreadable. */
const end = text => String(text).slice(-2000).replace(/^[\udc00-\udfff]/, '')

/** Waits for the clicks, in a small program too. */
async function listen($) {
  if (isListening) return
  isListening = true
  try {
    const env = await $.process.hookEnv()
    let text = ''
    for await (const piece of $.process.spawn({ argv: ['/bin/sh', '-c', LISTEN], env })) {
      if (piece.stream !== 'stdout') continue
      text += piece.text
      const lines = text.split('\n')
      text = lines.pop()
      for (const line of lines) await answer($, line)
    }
  } catch {}
  isListening = false
}

/** A click names a question and one of its own answers by their numbers: no words come in from outside. */
async function answer($, line) {
  let click
  try { click = JSON.parse(line) } catch { return }
  const text = click?.question === question?.number ? question?.answers[click?.answer] : undefined
  let isSent = false
  if (text !== undefined) {
    question = null
    try { isSent = (await $.prompt.submit({ text, asUser: true })).drop === undefined } catch {}
  }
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
      tell($, 'turn')
    }
    return next(e)
  })
  // This tool alone: a hook on every tool keeps web pages and searches from moving to the background.
  on('tool.call', { tool: BOX }, ($, e, next) => {
    if (e.agentId === undefined) box = { ask: e.ask, recap: e.recap, blocked: e.blocked, actions: e.actions }
    return next(e)
  })
  on('session.state', ($, e, next) => {
    tell($, 'state', { status: e.status, waitingFor: e.waitingFor, at: Date.now() })
    return next(e)
  })
  on('session.measure', ($, e, next) => {
    tell($, 'measure', { rateLimits: e.rateLimits, context: e.context })
    return next(e)
  })
  on('turn.complete', async ($, e, next) => {
    const result = await next(e)
    if (e.agentId === undefined) {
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
