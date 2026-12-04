# Behavior

## Choosing and rounds
- The region menu offers the 18 regions with a source, A to Z; Dnipropetrovsk Oblast adds DTEK Dnipro or CEK.
- A new region takes its first operator; a new region or operator asks for the queue again, and never for an address.
- The queue menu follows the operator's numbering: 1.1–6.2; Kyiv 1.1–60.1; DTEK Dnipro 1.1–18.1; Chernivtsi groups 1–12.
- The queue menu's last item, and the button under the prompt, open the operator's "find your queue" page in the browser.
- A round asks the chosen operator's sources in order until one gives the queue's schedule; no other region's.
- Rounds run every 15 minutes, a minute either way at random, at start, 3 s after a wake, and when the tab shows a
  schedule over 15 minutes old, no round or wait under way. Nothing is asked while the Mac sleeps, or once it's removed.
- A failed round doubles the wait, to 2 hours, but neither a wake's, which may beat the network, nor its retry 1 min on.
- A Retry-After, in seconds or as a date, holds its source back till then, a day at most, unless its page is optional.
- A request asks whether the saved answer changed (If-None-Match, If-Modified-Since); a 304 reads it again.
- Each source's last good answers are saved; after a relaunch they show with their age, never as new.
- A queue is gone only when every source answers without it and none fails: "Queue 5.2 no longer exists. Choose
  another." Only Kyiv, DTEK Dnipro, Chernivtsi and Mykolaiv can say so; the rest end in Svitlobot, whose missing file errs.
- A failed round says «Не вдалося оновити» for a day no schedule has, and drops the one shown if a source lacked the queue.
- A schedule unconfirmed for an hour stays, with its age; while it has today, «Не вдалося оновити» in the widgets and under a day it has.

## A schedule
- Kyiv wall-clock time: half-hour i is minutes 30·i to 30·i + 30 after midnight; DST skips an hour or reads one twice.
- Each half-hour is on (green), off (red), maybe (yellow: switching, or the operator's "may be off") or unknown (grey).
- A day that is waiting, unknown or under emergency outages is grey all day; one with no outages is on.
- An answer is shown only with 48 half-hours a day, each day once, and Kyiv's today there; other days are left out.
- YASNO: Definite off, NotPlanned on, a half-hour neither covers unknown. DTEK's format: first/second off and mfirst/msecond maybe for that half; maybe both.
- In OE_OUTAGE_DATA's files an m-word is maybe all hour, never on: it writes "off, then switching" as msecond.
- POE's switching half-hour is maybe; its empty page means no schedule today. Chernivtsi's "можливо заживлені" is maybe.
- Mykolaiv: OFF and SURE_OFF off, PROBABLY_OFF maybe; a day without the queue's rows is unknown; another queue's id
  rejects the answer. Svitlobot per hour: 0 on, 1 off, 2 off then on, 3 on then off.
- The notice, on its own day only, is the source's words: outage-data-ua's `attention`, POE's ГАВ or СГАВ today with
  its note; when POE's regimes fail, its table shows without one. It means emergency outages if POE's, or if a clause
  of `attention` names екстрені/аварійні відключення or ГАВ, not called off. Tab says so, widgets in red; Small drops Next.
- Yellow counts as on in every "when"; yellow by a change adds a possible time at its far end: on 16:30, possibly 17:00.

## The tab and Home
- Today or Tomorrow, the menus, the date, then today the half-hour's dot, "Power on in 0:59", quiet "or 1:29" if ahead.
- Without a schedule the headline says why: none for today, tomorrow's not out yet, emergency outages, updating, failed.
- Then the notice, and 24 hour rows in three columns, split into half-hours, the current hour outlined.
- Under them: «Оновлено N тому» by the operator's stamp, or the fetch if earlier or alone; the source with its credit
  (outage-data-ua: «графік не підтверджує наявності світла»; OE_OUTAGE_DATA: t.me/OUTAGE_CHAT; Svitlobot: CC BY 4.0);
  the disclaimer with the operator's schedule page.
- Times and dates are Kyiv's, 24-hour, and an end on the next day says so: "until 04:00 tomorrow". On a Mac that reads
  another time, the date line, "Now" and the notch say so. The clock ticks each minute, the tab shown or not.
- Home's "Now": Small, the current period and the next; Medium, Now and Next side by side; Wide, also 12 hour bars.
  Without them it says why, in the tab's words. Its header counts down, "Queue 5.1 · outage in 3:50", else the name.
- An on period notes its yellow yet to end: "possibly from 17:00", "possibly until 12:30", both, or "possible outage 14:00–14:30".
- Home's "Spiral", 2×1: today only, 00:00 at the top inside, clockwise and outwards to 24:00; passed halves dimmed.
  A hand crosses the turn that holds now, blinking each second while the window is open, steady with Reduce Motion.
  Inside, the queue and the header's countdown, else the state or why not as in "Now"; beside, Now over Next; no queue, "Now".

## Warnings, both off at first
- The notch, priority 5: while the schedule says off, a slashed bolt and "until 17:00"; a flash 10 minutes before an off.
- A notification `outages.off` 10 minutes before each off, once each, a relaunch included.
- While possible outages show, both come 10 minutes before the yellow just before an off: "…, possibly from 12:30".

## QA (a run with `--qa-features outages`; `onboarding press=close` first, so that `notify=on` opens the permission page)
- `outages region=poltava queue=5.1 now=2026-12-02T12:20:00+02:00 notch=on notify=off possible=on`, then per fixture in
  `fixtures/`: `sim internet url=<its URL> file=<name>`, `outages refresh`, `snapshot window=outages`; `state`'s `outages`.
- An emergency notice: kyiv-region; a dead queue: dnipropetrovsk 5.1, answers without it; no schedule today: POE's
  URL, an empty file; a DST day: a Svitlobot file for 2026-03-29 with `now=2026-03-29T05:00:00+03:00`.
