# Fixtures

What Claude Code sent to Vortex's socket file, one message a line, which the tests read from this folder: `at` (seconds from the first one; a time in the body counts from there too, in milliseconds), `path`, `headers`, `body`. Played on 2026-12-23 by the real `claude` with Vortex's plugin, in a home folder of its own and against a false API, so every word in them is made up; the paths were shortened to /Users/me.

| File | Claude Code | What happens |
| --- | --- | --- |
| `app-355-team.jsonl` | 2.1.355, as the Claude app runs it | a question with its box, answered by a click; Vortex away for a moment; a second question |
| `agents-355.jsonl` | the same | a script inside the chat, a question with options, a command refused, a stop |
| `errors-355.jsonl` | the same | two commands in one answer, then errors 401, 429, 400, 500 and 529 |
| `flow-355.jsonl` | the same | a workflow in the background |
| `measure-355.jsonl` | the same | turns while the limits grow, one of them left out, then the 5-hour limit is used up |
| `own-355.jsonl` | the same | a command, then two in one answer, the first of which the person's own hook allows at once |
| `asks-355.jsonl` | the same | thirteen requests: allowed, refused, refused with a stop, an option, his own words, skipped, stopped; the hook allows, refuses, picks an option; both at once; twice he was first |
| `agents-ask-355.jsonl` | the same | two commands in one answer; two agents in the background that both ask |
| `order-355.jsonl` | the same | 31 requests, among them three times two in one answer |
| `other-app-allows.jsonl` | the same | the person's own hook allows a command while Vortex's waits |
| `site-355.jsonl` | the same | ten sites, quick and slow, new and known; a server of another name stands for the app's, and all goes ten times faster; `mod/slow` was called `mod/site` then |
| `asks-354.jsonl` | 2.1.354 in a terminal | Yes, No, Esc and an option; then the hook's answers |
| `bg-354.jsonl` | 2.1.354, as the app runs it | an agent, then a command, in the background; an agent that asks as the turn ends |
| `term-354.jsonl` | 2.1.354 in a terminal | a command allowed, an overloaded API, `/clear` |
| `term-220.jsonl` | 2.1.220 in a terminal, so without the mod | the same |
| `life-354.jsonl`, `life-220.jsonl` | both | `claude -p` from a shell, from a chat of the app and from a terminal's chat; `hook2` and `mod2/…` are the plugin's files as they were changed meanwhile |

`wait/3` is the hook of the third request that could be answered here. `answers-closed` marks where a line that Vortex held was closed; it was no request.
