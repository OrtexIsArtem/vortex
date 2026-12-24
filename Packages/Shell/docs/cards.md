# Cards and lines at the closed notch

A feature asks the person with a card (`NotchCard`) and tells news with a line (`NotchLine`) in its entry of `@Shared(.notchCards)`; `NotchCardClient` brings it the answers. The shell alone decides when, where and how many show.

## When a request comes out
- For its first second it is new: its own app may have the answer by then. Then it waits until nothing holds it back:

| What holds it, checked in this order | It goes into the mark | The notch flashes | Until |
| --- | --- | --- | --- |
| Its app (`app`) is in front | after 30 s, or as the app leaves the front, and doesn't come out by itself any more | – | – |
| Vortex's window, a utility's cover or the onboarding shows (not its guide panel that stepped aside) | at once | once, if it was never out | 1 s after that has gone |
| An alarm flashes at the notch, unseen | at once | – | 1 s after it is seen, 60 s at most |
| Nobody has touched the Mac for 60 s | at once | once, if it was never out | 1 s after the person is back |
| A key went down less than 1 s ago | after 5 s | – | a pause of 1 s |
| The pointer is where the card would stand, or a mouse button is down | at once | – | the place is free |

- One with `startsInMark` goes straight into the mark and never comes out by itself; while its app is in front it is silent as any other.
- One the person called for (`isCalledFor`) waits for none of this and comes out at once, below.
- What the person does is read every 0.25 s while something waits to come out, every second while they are away, every minute while there is only the mark or a card, and never without requests and lines.
- Rewritten under its id a request changes in place: no new time and no new coming, and one that is over stays silent. Taken back and written again it is a new one.

## The card
- It hangs from the notch of the display with the pointer, or drops under the menu bar icon on a display without one; 440 pt wide, more on a wide notch or beside wide ears, and at most 380 high; one with a question, 560, or what the display has. New displays place it anew. It takes the keyboard only while the person writes an answer of his own: own-words.md, also where that bends a rule here.
- Where a click answers it, the question is never cut: up to three lines of 15 pt, more of them in 13 pt. An answer takes a second line rather than lose its end. That is so up to 600 letters and 60 (`NotchCard.longestTitle`, `longestAnswer`); longer ones, and the question of a card that nothing answers, are cut.
- The folded requests come out with a new one, beside it in the order they came; the hidden stay in the mark. A request that comes while a card is out joins its end, and only the count changes.
- After 20 s all of it folds. The pointer on it stops the time; once it has left, the rest goes on, at least 3 s, or exactly 3 s on a card called back. The 20 s start over as a request joins or another comes into sight.
- A card that came by itself may be read though nobody has touched it since what is in sight came: no pointer on it, no tick, no own words. After its 20 s the one who waits closes such a card (below), which takes 3.9 s; until then it can be read and its buttons work. The pointer stops that, and so does what starts the 20 s over. A touched card, one called back and one called for fold at once, and nothing that puts a card away waits for it.
- An answer, `open` and Hide do nothing for 0.5 s after the card comes out, another request comes into sight or the one there gets another title, another box, other rows (not only another `note`) or other buttons, and for 0.3 s after the pointer comes in. A turn does nothing for the first 0.25 s of the 0.5, while the last one still slides.
- For its first 0.5 s what came by itself lets clicks through to what is under it, and a card that goes does so until it has gone. An answer just given takes the second of two quick clicks too, as long as it stays (below).
- Without a main answer `open` is the white button at the right, as on a plan that can only be rejected here; under rows it stays a bare word at the left.
- An answer ends the request, and the next one's 0.5 s begin as that comes. `open` puts the whole card away: a request that waits `untilAnswered` is hidden, one `untilSeen` is over, the others fold.
- Hide puts the request in sight into the mark; one called back from there ends. A request that joins a card called back wasn't called back itself. After it the oldest one left comes into sight. After an answer the next one to its right does, so several questions go by one after another; at the end, the oldest one left.
- The arrows and two fingers sideways turn the card, one request at a time, and stop at the ends; two fingers tick the trackpad as it turns. They do so over a text that scrolls too; scrolling up and down never turns it.
- A request its feature takes back goes at once; one in sight under the pointer that already heard answers stays with its buttons off, "No answer needed any more", until the pointer leaves, the card turns or Hide.
- Vortex opening or an alarm puts the card away, and its requests wait again; those called back are hidden.
- Its app coming to the front ends a request `untilSeen`, wherever it is, and folds one `untilAnswered` that is out.
- While a card is out, its feature shows nothing in the ears. While a card or a line is out, hovering the notch opens nothing.

## A box
- It shows word for word what is asked, `−` before what goes, `+` before what comes, `→` before where it really leads and, where there are several lines, a dim `│` before any other; the rest of a long line has none, so it can't pass for the next one. Nothing in it is ever cut, nor is `text` above it, which elsewhere ends after three lines. What has no room in the box scrolls, and a line under it says so.
- The main answer does nothing and is grey until all of the box was in sight, of a long one its end. The other buttons work at once. It stays read as the card turns or comes back from the mark; another text or another warning has to be read anew.
- Beside a `warning` the main answer is never white, a yellow triangle stands before its words, and the one who waits is worried.

## Rows
- They stand under the question, above the buttons, at least 44 pt each, with all of `detail` under their title; `text` then stands under them. What doesn't fit scrolls, ends within the words of a row and fades there, so it shows that there is more; the question, the buttons and the limits stay in sight.
- The rows are the answers there: `open` and `write` are bare words at both ends, nobody stands on them, and there are no gaps between them.
- With `takesSeveral` each has a tick at its left: a click anywhere on the row sets it or takes it away, and the card stays. The main button stands white below them, grey until there is a tick, and sends them all (`.chose`). The ticks live as long as the request: they are there again after Hide, a turn or a fold.
- With a `sample` in any row a frame under them shows that of the row where the pointer last rested (0.1 s), the first one's until then: on its way down to the frame it changes nothing. That row stays lit. One without a sample leaves the frame empty.
- The frame has room for the longest sample, ten lines at most, whichever it shows. Where the card has less room it gives way first, down to three lines, and only then the rows scroll. A longer or a wider sample scrolls and fades where there is more; over a wider one two fingers sideways move that and don't turn the card. The main button doesn't wait for its end.
- In a list that the person calls for a row is one line of 44 pt, its title cut first.
- A click on a row is an answer. With `opens` it ends this card and brings out the one it names, with all that the mark holds beside it, as a click on the mark does; if that one is over or isn't asked, the click does nothing.
- A row with `isButton` false takes no click and doesn't light up under the pointer.

## A card the person calls for
- It comes out on the display with the pointer, alone, whatever holds others back. Vortex's window closes for it, what was out folds, and new requests wait until it has gone.
- It never goes into the mark: after its 20 s, 3 s after the pointer left it, with Hide, as Vortex opens, with an alarm or for another card the person calls for it ends, and its feature hears of it.
- Its feature takes it back at once, also from under the pointer.

## The mark
- It counts the folded, the hidden and the waiting requests that went into it; there is none while a card is out.
- The one who waits with the person looks out of it: awake, asleep once nothing in the mark has changed for 2 min, worried when one of them is a problem (`isProblem`). In the indicator a symbol stands for each mood.
- Its paws hang over the notch's lower edge: the pointer under that edge isn't at the notch, and a click beside the paws reaches what lies there.
- It stands in the ears instead of the entry of the feature whose request is the oldest in it (`NotchIndicator.insteadOf`), whose flashes and alarms go on; on displays without a notch it is a word beside the menu bar icon.
- A click on it, or hovering it while "Open on hover" is on, calls all of them back whatever holds them, the oldest in sight; an open window closes first. As long as a card called back doesn't hear its answers yet, a click on the notch does nothing either: it was meant for the mark, which hovering has just taken away.
- Requests that folded by themselves come out once more, once, when the person comes back after 5 min or more. One called back counts as hidden by hand from then on.
- A request `untilSeen` ends after an hour at the Mac, one that is out only as the card folds.

## Lines
- One at a time, never beside a card, which takes its place at once: the highest `priority` first, then the oldest.
- A line waits while Vortex is open, an alarm is unseen, nobody is at the Mac or the pointer is in its place, but only for 2 min at the Mac; while its `app` is in front it ends without coming out, and the feature hears that it was seen there (`isSeen`).
- It stays for `staysFor`; the pointer on it stops the time and leaves at least 1 s. A click opens it. Vortex opening or an alarm ends it.
- Rewritten under its id it shows the new text and its time starts over; one that has ended comes again only with another text.
- Every line at a place is as wide as the others, so one rewritten while it is out keeps its outline: 400 pt, more on a wide notch or beside wide ears. Longer words end in "…".

## How they move
- The black comes first and its words follow, row after row; on the way back the words go first. No word is ever cut by the edge or outside the black (CardMotionTests).
- The black grows out of the closed notch with its ears and goes back into the ears of that moment; what a card takes from the ears goes before the rest moves there, and what comes back waits for the black. What takes the place of a card or a line that is out keeps its black and its panel: only the words change, the new ones over the last of the old, and the edge follows.
- The white button is at its full white as answers begin to count. The answer pressed, a button or a row, lights up and stays alone, 0.12 s before the next request comes or 0.18 s before the card goes back.
- On the card the one who waits climbs on the white button, last of all. It looks where the pointer is, leaps for joy at an answer, whichever it is, and goes home into the notch, hops over to the next request or, as a line takes the card's place, fades with the button. It takes no clicks and no room, covers no words, and VoiceOver doesn't see it.
- To close a card it goes behind its button and comes up at the card's lower edge, under a bar of the limits if there are any, so it covers no letter. It pulls: the edge gives and springs back, and the words get dimmer for a moment. It looks at the reader, pulls harder, looks again, and at the third pull goes up with the card. Stopped, it lets go at once, looks away and is back on its button 1.4 s later.
- With Reduce Motion nothing grows, slides or blinks: everything fades, in the same order, and the ears change at once. The one who waits closes a card from its button, and only the words get dimmer, twice.
- Only transforms, opacities, blurs and the outline move, never the layout. Nothing runs while a card or the mark stands still, but for a blink or a look aside every 4–8 s, and none asleep, worried or with the display off.

## For all of them
- The feature hears every end but the ones it made itself (`NotchCardAnswer`), and one without a tab also that its ear was pointed at or clicked. One that stops loses its cards and lines without a word.
- Nothing they say is logged or saved.
