# Behavior

One checkable rule per line, in plain language. When and where a card or a line comes out, and how long it stays, the shell decides: Shell's docs/cards.md.

## A question
- An answer that ends with the next-step box of the Claude app brings out a card: the chat's name and folder, the question, the box's words under it, and its answers, the first one white. The box's own actions (commit, merge…) aren't offered.
- A click on an answer takes the card back at once and says that answer in that very chat. Nothing is ever answered without a click.
- If the chat refuses it, can't be reached or is silent for 2 s, the card comes back as "Couldn't send the answer" with the question and only the way to the chat; not if the chat has gone on meanwhile. While Claude works on what an agent or a timer brought, the chat refuses at once.
- Where a hook of the person's own holds each message up for over 2 s, the card says so too, though the answer still arrives.
- Without the box, an answer whose last line ends with "?" is a question as well: that sentence is the title, and there is only the way to the chat. One further up, or in a web address, isn't.
- It goes as the person writes in the chat, stops the turn or closes the chat, and as another question comes. An agent or a timer that wakes the chat leaves it; the same question again is the same card, with the words the box has now.
- Once the Claude app has put an idle chat to sleep, its question stays without the answers: nobody there would hear them. A blocking one then waits no longer than any other.
- A box marked as blocking waits until it is answered, any other question until the person has seen it, an hour at the Mac at most.
- "Open chat" opens that very chat in the Claude app; "Open iTerm2" only brings the terminal or the editor forward, while it runs. Where the app isn't known there is no such button.
- While the chat's app is in front it shows the chat itself: its cards and lines don't come out, and its question has been seen as the app comes to the front. That is only taken of the chat the person wrote to last in that app; as long as he has written to none, as after Vortex starts, only of one that is alone there. The questions of the app's other chats stay.

## What waits in the chat
- When Claude stands still for a word in the chat, a card says what for: a command, a file, a web page, a tool, a plan, its own question, a form or a sign-in. It has only the way there; under the title stand the reason or else the command, the address, how many questions there are (from two on), the plan's first three lines or the form's words.
- It goes as the chat goes on. An old terminal doesn't say that "Yes" was pressed: there it goes as the terminal comes to the front, and never comes out while that is in front, whichever of its tabs shows.
- A chat that waited already as Vortex started has such a card too, where Vortex knows its app; it goes as that app comes to the front.
- A chat has one such card at most; beside its question it is a second one. That of an agent in the background outlives the turn.

## Done, and errors
- Work lasts from a chat's first turn, whoever began it, until one ends with none of its agents running. In an old terminal, which doesn't tell that Esc has stopped a turn, it begins anew with what the person writes. While the Mac sleeps nobody works or waits: that time doesn't count.
- As it ends, "Done in 12 min · <name>" passes for 3 s with the first sentence of what came of it; which tasks, settings.md says. A question comes instead of it, and what the person stops is never done.
- Several since the line last passed are one line, "Done: 3 chats"; a click on it calls the chats, on any other its chat.
- An error passes for 10 s and says what to do: its servers are overloaded, sign in again, a payment problem, the limit is used up, or only that there is one.
- Passed unopened it leaves "!" in the mark until the chat goes on, unless the chat's app was in front; the used-up limit leaves nothing.

## The chats
- "Claude's chats" among Home's utilities, or its key, calls the card; the same again takes it away.
- Who waits for the person, or has a card, stands first, then who works, then the rest, each from the latest event on: "waits 3 min", "works 12 min" (under a minute the word alone), "done at 14:05", or "stopped at 14:05" after Esc or an error. Six rows, then "and 3 more".
- Of a question it says "waits" until the person has seen it, of a blocking one until he has answered; of neither once the chat sleeps.
- A row whose chat has a card brings that out; any other opens its chat, and is no button where the app isn't known.
- What Vortex has heard is there at once. A moment later `claude` lists the open chats: those that don't talk to Vortex join, without since when, and an old terminal, which tells neither Esc nor "Yes", is put right. Only once it has answered can the card say "No open chats".
- A chat at rest leaves the list 12 h after its last event, by the wall's clock; a closed one at once. The list starts anew with Vortex.

## Connecting
- One click adds Vortex's plugin to Claude Code. If that fails the step says why: not installed (with the link), too old, blocked by the organization, or only that it didn't work.
- Vortex looks whether the plugin is there as it starts and whenever the step or the settings show. Taken away in Claude Code it stays away until the next click.
- "Hears 1 of 3 open chats": the others were open before the plugin came and join after a restart of their own.
- "Show an example" calls a card with two buttons that answer nobody.
- Remove takes the cards away at once, then the plugin, also one that was switched off in Claude Code; Undo, or adding it again, brings back one that was connected. If the plugin stays, the feature's page in the catalog shows the command that takes it out.
- If Vortex can't listen to Claude Code at all, no chat has a card and it isn't connected, whatever `claude` says of the plugin; the step says that it didn't work, and each click tries anew.

## Who is heard
- Chats in the Claude app, in a terminal and in VS Code; never `claude -p`, scripts or programs that run Claude.
- Sessions in the background (`claude --bg`, agent view) aren't heard: Claude Code says that nobody sits there. They aren't in the list either. A workflow that goes on in the background counts as running agents.
