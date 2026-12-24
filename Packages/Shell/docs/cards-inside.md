# On a card, and how it moves

What a card can hold beside its question and its buttons, and how a card or a line comes, turns and goes. When it does is in cards.md.

## A box
- It shows word for word what is asked, `−` before what goes, `+` before what comes, `→` before where it really leads and, where there are several lines, a dim `│` before any other; the rest of a long line has none, so it can't pass for the next one. Nothing in it is ever cut, nor is `text` above it, which elsewhere ends after three lines. What has no room in the box scrolls, and a line under it says so.
- The main answer does nothing and is grey until all of the box was in sight, of a long one its end. The other buttons work at once. It stays read as the card turns or comes back from the mark; another text or another warning has to be read anew.
- Beside a `warning` the main answer is never white, a yellow triangle stands before its words, and the one who waits is worried.

## Rows
- They stand under the question, above the buttons, at least 44 pt each, with all of `detail` under their title; `text` then stands under them. What doesn't fit scrolls, ends within the words of a row and fades there, so it shows that there is more; the question, the buttons and the limits stay in sight.
- The rows are the answers there: `open` and `write` are bare words at both ends, nobody stands on them, and there are no gaps between them.
- With `takesSeveral` each has a tick at its left: a click anywhere on the row sets it or takes it away, and the card stays. The main button stands white below them, grey until there is a tick, and sends them all (`.chose`). The ticks live as long as the request: they are there again after Hide, a turn or a fold.
- With a `sample` in any row a frame under them shows that of the row on which the pointer last slowed down or rested for 0.1 s, the first one's until then: a quick way down to the frame changes nothing. That row stays lit. One without a sample leaves the frame empty.
- The frame has room for the longest sample, ten lines at most, whichever it shows. Where the card has less room it gives way first, down to three lines, and only then the rows scroll. A longer or a wider sample scrolls and fades where there is more; over a wider one two fingers sideways move that and don't turn the card. The main button doesn't wait for its end.
- In a list that the person calls for a row is one line of 44 pt, its title cut first.
- A click on a row is an answer. With `opens` it ends this card and brings out the one it names, with all that the mark holds beside it, as a click on the mark does; if that one is over or isn't asked, the click does nothing.
- A row with `isButton` false takes no click and doesn't light up under the pointer.

## A card the person calls for
- It comes out on the display with the pointer, alone, whatever holds others back. Vortex's window closes for it, what was out folds, and new requests wait until it has gone.
- It never goes into the mark: after its 20 s, 3 s after the pointer left it, with Hide, as Vortex opens, with an alarm or for another card the person calls for it ends, and its feature hears of it.
- Its feature takes it back at once, also from under the pointer.

## How they move
- The black comes first and its words follow, row after row; on the way back the words go first. No word is ever cut by the edge or outside the black (CardMotionTests).
- The black grows out of the closed notch with its ears and goes back into the ears of that moment; what a card takes from the ears goes before the rest moves there, and what comes back waits for the black. What takes the place of a card or a line that is out keeps its black and its panel: only the words change, the new ones over the last of the old, and the edge follows.
- The white button is at its full white as answers begin to count, over a pointer at rest half a second before. The answer pressed, a button or a row, lights up and stays alone, 0.12 s before the next request comes or 0.18 s before the card goes back.
- On the card the one who waits climbs on the white button, last of all. It looks where the pointer is, leaps for joy at an answer, whichever it is, and goes home into the notch, hops over to the next request or, as a line takes the card's place, fades with the button. It takes no clicks and no room, covers no words, and VoiceOver doesn't see it.
- To close a card it goes behind its button and comes up at the card's lower edge, under a bar of the limits if there are any, so it covers no letter. It pulls: the edge gives and springs back, and the words get dimmer for a moment. It looks at the reader, pulls harder, looks again, and at the third pull goes up with the card. Stopped, it lets go at once, looks away and is back on its button 1.4 s later.
- With Reduce Motion nothing grows, slides or blinks: everything fades, in the same order, and the ears change at once. The one who waits closes a card from its button, and only the words get dimmer, twice.
- Only transforms, opacities, blurs and the outline move, never the layout. Nothing runs while a card or the mark stands still, but for a blink or a look aside every 4–8 s, and none asleep, worried or with the display off.
