# Behavior

## Choosing and rounds
- The region menu offers the 18 regions with a source, A to Z; Dnipropetrovsk Oblast adds DTEK Dnipro or CEK.
- A new region takes its first operator; a new region or operator asks for the queue again, and never for an address.
- The queue menu follows the operator's numbering: 1.1–6.2; Kyiv 1.1–60.1; DTEK Dnipro 1.1–18.1; Chernivtsi groups 1–12.
- The queue menu's last item, and the button under the prompt, open the operator's "find your queue" page in the browser.
- A round asks the chosen operator's sources in order until one gives the queue's schedule; no other region's.
- Rounds run every 15 minutes, a minute either way at random, at start, and 3 s after a wake.
- A round also runs when the tab shows a schedule over 15 minutes old, with no round or wait under way.
- Nothing is asked while the Mac sleeps, or once the feature is removed.
- A failed round doubles the wait, to 2 hours.
- A wake's round may beat the network: when it fails, one more comes 1 min on, and neither failure doubles the wait.
- A Retry-After, in seconds or as a date, holds its source back till then, a day at most, unless its page is optional.
- A request asks whether the saved answer changed (If-None-Match, If-Modified-Since); a 304 reads it again.
- Each source's last good answers are saved; after a relaunch they show with their age, never as new.
- A queue is gone only when every source answers without it and none fails: "Queue 5.2 no longer exists. Choose another."
- Only Kyiv, DTEK Dnipro, Chernivtsi and Mykolaiv can say a queue is gone; the rest end in Svitlobot, whose missing file errs.
- A failed round says «Не вдалося оновити» for a day no schedule has, and drops the one shown if a source lacked the queue.
- A schedule unconfirmed for an hour stays, with its age; while it has today, «Не вдалося оновити» in the widgets and under a day it has.

## A schedule
- Kyiv wall-clock time: half-hour i is minutes 30·i to 30·i + 30 after midnight; DST skips an hour or reads one twice.
- Each half-hour is on (green), off (red), maybe (yellow: switching, or the operator's "may be off") or unknown (grey).
- A day that is waiting, unknown or under emergency outages is grey all day; one with no outages is on.
- An answer is shown only with 48 half-hours a day, each day once, and Kyiv's today there; other days are left out.
- YASNO: Definite off, NotPlanned on, a half-hour neither covers unknown.
- DTEK's format: first/second off and mfirst/msecond maybe for that half; maybe both.
- In OE_OUTAGE_DATA's files an m-word is maybe all hour, never on: it writes "off, then switching" as msecond.
- POE's switching half-hour is maybe; its empty page means no schedule today.
- Chernivtsi's "можливо заживлені" is maybe.
- Mykolaiv: OFF and SURE_OFF off, PROBABLY_OFF maybe; a day without the queue's rows is unknown; another queue's id rejects the answer.
- Svitlobot per hour: 0 on, 1 off, 2 off then on, 3 on then off.
- The notice, on its own day only, is the source's words: outage-data-ua's `attention`, POE's ГАВ or СГАВ today with its note.
- When POE's regimes fail, its table shows without a notice.
- A notice means emergency outages if POE's, or if a clause of `attention` names екстрені/аварійні відключення or ГАВ, not called off.
- Under emergency outages the tab says so, and the widgets say so in red; Small drops Next.
- Yellow counts as on in every "when"; yellow by a change adds a possible time at its far end: on 16:30, possibly 17:00.

## The tab and Home
- Today's headline (`OutagesView` tells the tab's order): the current half-hour's dot and the time to the next change, "Power on in 0:59".
- While possible outages show, a quieter countdown to that change's possible time, if still ahead, follows: "or 1:29".
- Without a schedule the headline says why: none for today, tomorrow's not out yet, emergency outages, updating, failed.
- Then the notice, one line when it means emergency outages: "Emergency outages are on. The schedule may not hold. (ГАВ)", the source's words gray; then 24 hour rows in three columns, split into half-hours, the current hour outlined.
- Under them, «Оновлено N тому» goes by the operator's stamp, or by the fetch if earlier or alone.
- Then the source, with its credit: outage-data-ua «графік не підтверджує наявності світла», OE_OUTAGE_DATA t.me/OUTAGE_CHAT, Svitlobot CC BY 4.0.
- Last, the disclaimer, with the operator's schedule page, unless the schedule shown came from that page's site, as POE's does.
- Times and dates are Kyiv's, 24-hour, and an end on the next day says so: "until 04:00 tomorrow".
- On a Mac that reads another time, the date line, "Now" and the notch say the times are Kyiv's.
- The clock ticks each minute, the tab shown or not.
- Home's "Now": Small, the current period and the next; Medium, Now and Next side by side; Wide, also 12 hour bars.
- Without periods "Now" says why, in the tab's words.
- "Now"'s header counts down to the next change, "Queue 5.1 · outage in 3:50"; without one to count to, it names the feature.
- An on period notes its yellow yet to end: "possibly from 17:00", "possibly until 12:30", both, or "possible outage 14:00–14:30".
- Home's "Spiral", 2×1, shows today only, never tomorrow; `OutagesSpiralWidget`'s doc comment tells what it draws, and when.

## Warnings, both off at first
- The notch, priority 5: while the schedule says off, a slashed bolt and "until 17:00"; a flash 10 minutes before an off.
- A notification `outages.off` 10 minutes before each off, once each, a relaunch included.
- While possible outages show, both come 10 minutes before the yellow just before an off: "…, possibly from 12:30".
