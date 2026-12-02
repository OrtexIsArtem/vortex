# Behavior

## Choosing
- The region menu offers the 18 regions with a source, in alphabetical order; others aren't offered.
- A region has one operator, except Dnipropetrovsk Oblast: DTEK Dnipro or CEK, in a menu of its own.
- Choosing a region takes its first operator; choosing a region or an operator asks for the queue again.
- The queue menu lists the operator's numbering: 1.1–6.2; Kyiv 1.1–60.1; DTEK Dnipro 1.1–18.1; Chernivtsi groups 1–12.
- The queue menu's last item, and the button under the prompt, open the operator's "find your queue" page in the browser.
- Vortex never asks for or sends an address.
- A saved queue the operator no longer has: "Queue 5.2 no longer exists. Choose another.", and no schedule.

## A schedule
- Schedules are Kyiv wall-clock time: half-hour i of a day is minutes 30·i to 30·i + 30 after Kyiv midnight.
- When the clocks go forward, the skipped hour's half-hours never come and the countdown skips them.
- When the clocks go back, both passes of the repeated hour read the same half-hours.
- Each half-hour is on (green), off (red), maybe (yellow: switching, or the operator's "may be off") or unknown (grey).
- A day that is waiting, unknown or under emergency outages is grey all day, never green.
- A day the operator says has no outages is on all day.
- A source's answer is shown only if every day has 48 half-hours, no day comes twice, and Kyiv's today is there.
- An answer without the queue, or failing those checks, is rejected, and the region's next source is tried.
- Days other than today and tomorrow are left out of an answer.
- YASNO: Definite is off, NotPlanned on; a half-hour no interval covers is unknown.
- DTEK's format: first/second are off for that half hour, maybe/mfirst/msecond maybe for it.
- POE: the switching half-hour is maybe; an empty page means no schedule today.
- Chernivtsi: "можливо заживлені" is maybe. Mykolaiv: OFF and SURE_OFF are off, PROBABLY_OFF maybe.
- Svitlobot, per hour: 0 on, 1 off, 2 off then on, 3 on then off, null unknown; it writes the operators' maybe as off.
- The emergency notice is the source's own words: outage-data-ua's `attention`, POE's ГАВ or СГАВ today ("ГАВ з 08:00").

## The next change
- While on: the first half-hour off, maybe or unknown. While off or maybe: the first one on or unknown.
- None while the state is unknown. It counts on into tomorrow; past the schedule's last day is unknown.

## The tab
- Today or Tomorrow; under it, the region, operator and queue menus.
- The day's date, then today the time to the next change with the current state's colour: "Power on in 2:02".
- With no schedule for today: "No schedule for today"; tomorrow not out: "Tomorrow's schedule isn't out yet".
- Under emergency outages: "Emergency outages instead of the schedule".
- The notice, when the source has one, then 24 hour rows in three columns, each row split into its half-hours.
- Today's current hour is outlined. Times are 24-hour Kyiv time; a period ending at midnight ends at 24:00.

## The widget on Home
- Small: the current period, its state and times, and the next one.
- Medium: Now and Next side by side, and the time to the next change.
- Wide: also today's 48 half-hours, the past ones dimmed and the current one marked.
- Without a queue it asks for one.
