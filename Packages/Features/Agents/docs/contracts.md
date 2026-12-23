# Contracts

## Provides
- `AgentsModule`: id `agents`, a feature without a tab: its settings, the step that connects Claude Code (`hasOnboardingStep`), and the utility action `agents.chats`.
- Its entry in `@Shared(.notchCards)`: what Claude's chats ask and tell, written nowhere else.
- Its entry in `@Shared(.notchIndicators)`: the markers of the limits, behind all others (priority −1), with what is left of them in one ear (`inOneEar`).
- `eraseData()` takes the plugin out of Claude Code.

## Uses
- VortexCore: `TablessModule`, `NotchCard` and `NotchCardClient`, `NotchIndicator`, `Companion`, `Leftover`, `DataFolder`.
- VortexPlatform: `LocalSocketClient` (hears Claude Code), `ClaudeCodeClient` (the only commands it is asked with, and where a process's program lies), `ClaudeFinder`, `FileClient` (the plugin's files), `AppsClient` and `ActiveAppClient` (a chat's app).

## Inside
- Sources/AgentsBridge.swift is what its two halves say to each other: `ChatEvent`s of chats one way, an answer as two numbers or a decision on a request's number the other.
- The bridge, Sources/Bridge, knows nothing of cards; the feature knows nothing of hooks, sockets or commands.

## Coming to Claude Code and leaving it
- Vortex writes a plugin of four files into its own folder, DataFolder/Agents/plugin; only `claude` itself changes Claude Code's files.
- The `claude` that is asked: the person's own command, else the newest copy inside the Claude app, the first of them from 2.1.78 on.
- Connecting: the files, `plugin marketplace add`, `plugin install`. What `plugin list` shows then has the last word, whatever the commands said; if it fails, `plugin marketplace remove` takes back what they did.
- Removing: `plugin marketplace remove`, judged by `plugin marketplace list`. That list names Vortex's as long as anything of it is there, also when the plugin was switched off or uninstalled inside Claude Code; where it isn't named nothing is removed.
- In settings.json Vortex changes only `extraKnownMarketplaces.vortex-local` and `enabledPlugins`. Claude Code writes the file anew, in its own format and without what it can't read, such as the permission rule `bash(ls)`.
- Each start of the feature writes the files anew that differ; a chat reads them as it starts.
- A chat that is open as the plugin comes joins by itself within seconds in a terminal with mods; in an older one and in the Claude app only after a restart.
- A chat that is open as the plugin goes keeps it until it ends, and shows an error at each hook if the plugin's folder is missing: so after Erase Data an empty folder stays.

## What Claude Code tells
- It comes over a socket file, DataFolder/Agents/vortex.sock, which only this user's programs can open: HTTP, one `POST` a message, answered at once and, but for a permission's, with nothing.
- If the listener fails, or the file is taken away, alone or with the folder, Vortex writes the plugin's files anew and listens again after 5 s; the lines it holds live on. Only where it can't listen at all does the stream of events end.
- Seven hooks tell of a chat's start and end, the person's words, a permission, a form, a turn's end and its error. Only a permission's prints anything, the click's answer; Claude Code waits for that one, and at the end a second at most.
- The mod, register.js, tells who wrote, when a turn begins and ends, when a wait begins and is over (of the chat's state nothing else), and Claude's question. Claude Code has mods from 2.1.287 on, in the Claude app from 2.1.286 on.
- It also tells how much of the 5-hour and the weekly limit is used and how full the chat is, as Claude Code measures it after a turn and as a limit moves by a point: whole percents, rounded down. Either limit may be missing; limits of other kinds are left out.
- Both tell with the same `curl`, a small program for each message, so with Vortex gone or hung a turn takes as long as without the plugin: for a request of the mod's own the next one would wait.
- The words go by that program's input, never in its arguments, which anyone on the Mac can read.
- Each message says who speaks: the process, how it was started, its app, and whether a person sits there.
- With the mod its word says when something happened, and a hook's, which may come before it, only what: the command that waits, the kind of the error, the agents of a workflow.
- Words may come late and out of order. A change of the chat's state says when it happened (`at`): it ends the request whose wait is over and those that came before it, so the second of two keeps its title.
- The mod hooks four tools by their names, the box's and the Claude app's three that open a site: a hook on every tool keeps Claude Code's web pages and searches from moving to the background. The app tells nobody that it asks about a site, so the mod says when one of those takes long, and when that is over.
- Only the chat's state ends a wait: an agent in the background still asks after a turn's end or the person's words. Without the mod its end shows only in the chat's next word.
- A menu that the person opens in a terminal is no wait. An answer without a word is a stop: so a turn ends whose prompt he refuses with Esc.
- A process that ends without a word: its chats sleep in the Claude app and are closed elsewhere.
- A name comes with the hooks once the chat has one; a chat without one is looked up in `claude agents` as it stops. A folder's name with two hex digits is Claude Code's stand-in for no name.

## Who is heard
- Chats of a terminal and of the Claude app; in the app only from a program of the app's own folder, as a script inside a chat passes for the chat by all else.
- A chat in VS Code from its mod's first word on: it is the one thing that a script inside it doesn't have.
- Never one where Claude Code says that nobody sits there: `claude -p`, the SDK, and a session in the background (`claude --bg`), also while a person writes in it. Such a one tells only its start: `claude agents` lists a script like a chat, and nothing else tells them apart.
- `openChats()` leaves scripts and sessions in the background out, and calls a chat heard that has spoken, or that came after the plugin and before this Vortex. The app of a terminal's chat that hasn't spoken is the one its process runs in; under tmux it stays unknown.

## What a click can allow
- A permission's hook gives its request and gets a number, or nothing, and ends; then it waits at `/wait/<number>`, a day at most, while Claude Code asks in its own window as well. The first step takes 2 s at most, so a hung Vortex holds nobody up.
- No number: without the mod, as nobody would say that the wait is over; for an agent in the background of a terminal, whose own dialog waits for the hooks; for a plan, a form, several questions, and what the card can't show whole.
- A number is random and never comes again. The first hook that waits for it keeps the place, any other gets nothing.
- The answer goes to the hook of the very request that was shown, once: this one call as it is, never a rule for later or a changed command, or one option of a question. As a request ends, however it does, its hook is let go without a word, and Claude Code asks by itself.
- The risk that stays: a program of this user could sit down at the socket file in Vortex's place and allow everything. It could as well give Claude Code a hook of its own.

## What it can do
- All that comes in is data and may be anyone's: over a megabyte, nested deeper than 64 levels, broken or unknown it changes nothing. A chat's id must be a UUID, texts are cut at 2,000 characters, names at 200, and 50 chats are kept at most.
- A click goes down the line that the chat's mod holds open, as `{"chat":"<its id>","question":1,"answer":0}`. The mod says the words Claude itself proposed, once, only while that question lives and never during a turn, as Claude Code would keep them until its end.
- The question dies as the person writes, by an answer, a stop or the next question; a turn that a background task began leaves it.
- An answer counts as sent once the mod says so within 2 s.
