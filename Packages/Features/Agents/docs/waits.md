# What Claude waits for

When Claude stands still for a word of the person, a card says what for. One checkable rule per line.

## Answered at the notch
- A permission: what Claude wants to do, why, in Claude's words, and in a frame all of it word for word, with Deny, Allow and the way to the chat. Every field stands there, known or not, and what draws nothing is written out, as `⟨U+202E⟩`; only what says nothing is left out, a change's `replace_all: false` and the empty line after a new file's last line break. The reason stands above the frame if it is one line of 100 letters at most and hides nothing, otherwise in it.
- The card tells all that Claude Code's own dialog tells. So where a file, read or changed, lies elsewhere than its path says, as by a link, its real place stands first in the frame: `→ /Users/me/Library/LaunchAgents/a.plist`.
- Allow is for this one call, and works only once all of the frame was in sight (Shell's cards-inside.md). Deny tells Claude that the person refused, not to try another way, and to ask what he wants.
- The title of a Write says whether it makes a new file or replaces the one that is there, or only that it writes it, where nobody has looked.
- Another server's tool has the server's name in the title, or its own where the server's is a UUID, as with the connectors of the Claude app; `_` is drawn there as a space. The frame has both, `github: create_issue`.
- The Claude app's own tools are called by what they do: let Claude into a folder, move the chat to another one, archive a chat, stop another chat; a page in its browser is a web page like any other. The frame has the rest of the request. Claude Code says whose tool it is, so a server that only takes such a name is any other server.
- Another server's tool with a text `command`, as Keys' `run`, asks "Run a command?" as Bash does; its name stands first in the frame.
- Claude's own questions, up to four asked together, each with two to four options: a card each, all there at once. The options are rows with what they mean, and what Claude has drawn of one stands in a frame below them (Shell's cards-inside.md). A click on one answers it; where several may be chosen it ticks one, and "Answer" sends them. "Other…" takes his own words, which Claude reads as it does those from its app. All of it stands there whole, without the marks that behavior.md names.
- Claude reads the answers to its questions together, once the last one is in; until then the cards of the answered ones are gone, and the others stay. Answered in the chat meanwhile, or one of them put away here for good, all go: Claude takes no half of the answers.
- Words under a command's frame warn of `rm`, `sudo`, `--force` (`-f` after `push`), `reset --hard` and of what is downloaded and run. It is a hint, not a guard.
- The card goes with the click. If the chat still waits for that very request 2 s later, "Couldn't send the answer" comes in its place, once for all its questions, with the way to the chat and his own words to copy.
- Tried in the Claude app's way of asking and in a terminal; not in VS Code, which asks as the app does.

## Only refused at the notch
- A refusal is always safe. So what can't be allowed here has Deny and the way to the chat, and no frame: under the title stand the reason or else the command, the address or what is searched for.
- That is what the card can't show whole: over 200 lines or 20,000 characters, letters written from right to left, two fields whose names Swift takes for one, a path with `..` and a file that nobody found.
- It is also over 500 emoji or other letters put together of parts, which are drawn slowly, and over three marks on one letter, which cover the lines around it.
- And what only another dialog tells in full: a command for which Claude Code suggests to allow a folder but not the command itself, as where that leads, through a link, a hook isn't told; and to delete chats, or to archive or stop one that the request names only by its number, as only the app's own card says which.
- A plan has Reject: Claude stops, still in plan mode, as after that button in the app. How to go on after a plan only the chat asks, as the app gives a hook neither its buttons nor its modes. Under "The plan is ready" stands the plan's heading, or without one its first three lines.

## Answered only in the chat
- A form, a sign-in, anything in an old terminal or of an agent in the background of a terminal, and what Claude Code asks only after its hooks.
- Questions that the cards can't show whole, all of them if it is so with one: a question over 600 letters, an answer over 60, a line break or anything hidden in either, over 600 letters on what an answer means, a drawing over 200 lines. Also two questions in the same words, as Claude Code knows an answer by them.
- So it is too with the two answers that Claude proposes at the end of its own: then the card has neither. Nor does it take his own words where it can't show the question whole.
- Such a card has only the way there. Under the title of several questions stands how many there are, under a form's its words, and otherwise the same as above.

## What a click can allow
- A permission's hook gives its request and gets a number, or nothing, and ends; then it waits at `/wait/<number>`, a day at most, while Claude Code asks in its own window as well. The first step takes 2 s at most, so a hung Vortex holds nobody up.
- In plan and auto mode Claude Code may ask only once every hook has ended. So a hook waits on only if its chat says within 2 s that it waits too; otherwise it goes, and the card that comes then has only the way to the chat.
- No number: without the mod, as nobody would say that the wait is over; for an agent in the background of a terminal, whose own dialog waits for the hooks; for a form, and for questions that the cards can't show whole.
- With the number of a request about one file (Read, Write, Edit, NotebookEdit) the hook gets its path, looks where that really lies, a new file as its nearest folder does, and tells it at `/place/<number>`. The answers come once it has. It looks beside the wait, so a disk that is gone keeps nobody.
- A number is random and never comes again. The first hook that waits for it keeps the place, any other gets nothing.
- The answer goes to the hook of the very request that was shown, once: this one call as it is, never a rule for later or a changed command; or, to questions, their options or his own words, which a permission never takes. As a request ends, however it does, its hook is let go without a word, and Claude Code asks by itself.
- A risk that stays: with the person's own rule `ask: Bash` Claude Code tells a hook nothing of the folder, so the card doesn't say that a command leads elsewhere. Nor does it where Claude Code's own dialog gives no reason: `cat key` with `key` a link.
- Another: a program of this user could sit down at the socket file in Vortex's place and allow everything. It could as well give Claude Code a hook of its own.

## When it goes
- As the request is answered, wherever that was, also by a hook of the person's own. A turn's end or the person's next words end no wait: an agent in the background still asks.
- An old terminal doesn't say that "Yes" was pressed: there it goes as the terminal comes to the front, and never comes out while that is in front, whichever of its tabs shows.
- A chat that waited already as Vortex started has such a card too, with only the way there and where Vortex knows its app; it goes as that app comes to the front.
- A chat has the cards of one request at most, its oldest; beside its question they come second. Another request is another card, even with the same words.
- When two agents wait and the first is answered in the app, its card stays until the other is answered too, as nothing tells; a click on it changes nothing.

## What the Claude app may be asking about
- Some things the app asks and tells nobody: only that Claude's step takes long shows it. Then a card says that Claude may be waiting in the chat, about what, and has the way there. It goes as the step ends, of several at once as the last one does.
- Whether Claude may open a site: opening one takes over 10 s, or over 40 s among other steps. Not for a site that this chat has opened before, `localhost`, an IP address, "back" or a dev server by its name. One that was refused or stopped counts as new again.
- Whether the person trusts the folder of a new chat, or wants a new chat for his task at all: starting one takes over 3 s. The card has the folder's name or the task's title.
- It never comes out while the Claude app is in front; after 30 s there it goes into the mark. Beside a permission it is a second card.
