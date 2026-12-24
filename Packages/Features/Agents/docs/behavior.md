# Behavior

One checkable rule per line, in plain language. What Claude stands still for is in waits.md. When and where a card or a line comes out, and how long it stays, the shell decides: Shell's docs/cards.md.

## A question
- An answer that ends with the next-step box of the Claude app brings out a card: the chat's name and folder, the question, the box's words under it, and its answers, the first one white. The box's own actions (commit, merge…) aren't offered.
- Pairs of backticks and of `**` round words aren't drawn, neither in a question nor in its answers and what they mean; what goes back to Claude has them. A mark alone or in a path stays, as does a link, and a permission is shown word for word.
- A click on an answer takes the card back at once and says that answer in that very chat. "Other…" brings a line to write in, and what the person sends goes the same way, letter for letter (Shell's own-words.md). Nothing is ever answered without his click or his Return.
- If the chat refuses it, can't be reached or is silent for 2 s, the card comes back as "Couldn't send the answer" with the question and only the way to the chat; not if the chat has gone on meanwhile. While Claude works on what an agent or a timer brought, the chat refuses at once.
- His own words come back on that card to be copied, also if the chat has gone on. Those that begin with "/" always do: Claude Code takes them for a command of its own.
- Where a hook of the person's own holds each message up for over 2 s, the card says so too, and goes, his words with it, as the answer arrives after all.
- Without the box, an answer whose last line ends with "?" is a question as well: that sentence is the title, and there are "Answer…" and the way to the chat. One further up, or in a web address, isn't.
- It goes as the person writes in the chat, stops the turn or closes the chat, and as another question comes. An agent or a timer that wakes the chat leaves it; the same question again is the same card, with the words the box has now.
- Once the Claude app has put an idle chat to sleep, its question stays without the answers: nobody there would hear them. A blocking one then waits no longer than any other.
- A box marked as blocking waits until it is answered, any other question until the person has seen it, an hour at the Mac at most.
- "Open chat" opens that very chat in the Claude app; "Open iTerm2" only brings the terminal or the editor forward, while it runs. Where the app isn't known there is no such button.
- While the chat's app is in front it shows the chat itself: its cards and lines don't come out, and its question has been seen as the app comes to the front. That is only taken of the chat the person wrote to last in that app; as long as he has written to none, as after Vortex starts, only of one that is alone there. The questions of the app's other chats stay.

## A task that Claude suggests
- What Claude suggests by itself to do in a chat of its own is a card as its turn ends, after the question's: the task's title, up to three lines of what that chat would be told, "Start session", "Do it here" and the way to the chat.
- A click says it in the chat in words, "Start the session “…”", as the app tells nobody of its own two buttons. They are the person's words, so a question that still stands is over too. While the chat works Claude Code says them once that turn is over, and not at all if the person stops it.
- Nobody waits for it, and whatever the chat goes on with leaves it, as in the app: he can answer the question and then the task. It goes once the person has seen it, with his own words there, or with what a later turn suggests. Once the chat sleeps it has only the way there.

## Done, and errors
- Work lasts from a chat's first turn, whoever began it, until one ends with none of its agents running. In an old terminal, which doesn't tell that Esc has stopped a turn, it begins anew with what the person writes. While the Mac sleeps nobody works or waits: that time doesn't count.
- As it ends, "Done in 12 min · <name>" passes for 3 s with the first sentence of what came of it; which tasks, settings.md says. A question or a suggested task comes instead of it, and what the person stops is never done.
- Several since the line last passed are one line, "Done: 3 chats"; a click on it calls the chats, on any other its chat.
- An error passes for 10 s and says what to do: its servers are overloaded, sign in again, a payment problem, or only that there is one. Of a used-up limit see below.
- Passed unopened it leaves "!" in the mark until the chat goes on, unless the chat's app was in front.

## The limits
- At the bottom of every card stand how much of the account's 5-hour and weekly limit is used and how full this chat is; on the chats' card the two limits alone, each with its reset: "Resets at 16:27", on another day with the date. Nothing stands there until Claude Code has told of one.
- The numbers are Claude Code's own, from whichever chat told a new one last: what a chat only repeats, as each does after a turn, is none. From 10 minutes on the card says "as of 14:05", the older of the two times. Past its reset a limit is a dash, not 0, until the next number.
- As a limit reaches its threshold (settings.md) a line says so for 6 s, "72% of the 5-hour limit used", of two at once the one with more used. Only once it has passed is there a marker: `5h 72%` left of the notch, `w 91%` right of it.
- That is said once until the limit's reset, also across a relaunch. A number under the threshold, as after the week was reset by hand or with a higher threshold, makes it news again; one with another reset doesn't: of a second account, or of five hours reset by hand, the word comes only once the first reset has passed. Held back while nobody is at the Mac, it says the number of then, and nothing once the limit has started over.
- The markers stand there while a chat works, its agents in the background too, and 5 minutes more; an old terminal's work doesn't count, as it never tells of Esc, nor that of a chat that waits for the person. At its reset a marker goes by itself.
- Beside the sign of one other feature there is the marker with more used, beside two, or while someone waits in the mark, none.
- A click on a marker, on its text beside the menu bar icon or on the line calls the chats; so does hovering a marker while "Open on hover" is on.
- A used-up limit that stops Claude is one line for all its chats, 10 s: "5-hour limit reached" and its reset, of two the later one. Once it has passed only a chat the person has written in since brings it again, or any that stops later if Vortex has no number of that limit. A click opens the chat, or calls the chats if there are several. It leaves no "!", and is no news any more once the limit is back.

## The chats
- "Claude's chats" among Home's utilities, or its key, calls the card; the same again takes it away.
- Who waits for the person, or has a card, stands first, then who works, then the rest, each from the latest event on: "waits 3 min", "works 12 min" (under a minute the word alone; they go on while the card is out), "done at 14:05", or "stopped at 14:05" after Esc or an error. Six rows, then "and 3 more".
- Of a question it says "waits" until the person has seen it, of a blocking one until he has answered; of neither once the chat sleeps.
- A row whose chat has a card brings that out; any other opens its chat, and is no button where the app isn't known.
- What Vortex has heard is there at once. A moment later `claude` lists the open chats: those that don't talk to Vortex join, without since when, and an old terminal, which tells neither Esc nor "Yes", is put right. Only once it has answered can the card say "No open chats".
- A chat at rest leaves the list 12 h after its last event, by the wall's clock; a closed one at once. The list starts anew with Vortex.

## Connecting
- As the feature is added, in the onboarding or in the catalog, Vortex's plugin is added to Claude Code; later one click does it. If that fails the step says why, with "Try again": not installed (with the link), too old, blocked by the organization, or only that it didn't work.
- Vortex looks whether the plugin is there as it starts and whenever the step or the settings show. Taken away in Claude Code it stays away until the next click.
- "Open chats join after Claude restarts": they were open before the plugin came. Once one of them is heard it says how many are ("Hears 2 of 3 open chats"), and nothing once all are.
- "Show an example" calls a card whose answers go to nobody.
- Remove takes the cards away at once, then the plugin, also one that was switched off in Claude Code. Removed before its turn to be connected, the feature stays out of it. Undo, or adding it again, connects it as Add does, also where he had taken the plugin away in Claude Code himself. If the plugin stays, the feature's page in the catalog shows the command that takes it out.
- If Vortex can't listen to Claude Code at all, no chat has a card and it isn't connected, whatever `claude` says of the plugin; the step says that it didn't work, and each click tries anew.

## Who is heard
- Chats in the Claude app, in a terminal and in VS Code; never `claude -p`, scripts or programs that run Claude.
- Sessions in the background (`claude --bg`, agent view) aren't heard: Claude Code says that nobody sits there. They aren't in the list either. A workflow that goes on in the background counts as running agents.
