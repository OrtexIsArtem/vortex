# Behavior

## Levels
- An air alert is yellow (drones) or red (missiles, ballistics, massed attacks); both levels, none or an unknown one is red.
- An air alert of 24 hours or more is long running: darker red, never news, left out of the tab's count.
- A fresh air alert outranks a long-running one; red outranks yellow.
- Other kinds (artillery, street fighting, chemical, radiation, other) are badges and list items: never a fill, never yellow.
- A hromada is under the alerts on itself, its raion and its oblast; Kyiv, Kharkiv, Zaporizhzhia and Crimea under their own only.

## Freshness
- Live: the last good answer is at most 30 s old, its snapshot at most 60 s old, with no failure or wake since. Only Live says "No alert".
- Delayed, the data up to 3 min old: areas under an alert keep it, "as last known"; the others are unknown, grey and hatched.
- No data, older or never loaded: every area is unknown, and every surface says "No data".
- Age counts on the Mac, sleep included; a failure or being offline never refreshes it; after a wake, never Live until an answer.
- Snapshots are never saved: a start shows No data until the first answer.

## Sources
- siren.pp.ua's whole list, every 10 s and up to 2 s more, with its ETag; a 304 says it holds. Never one region.
- Errors double the wait to a minute at most; a 429 waits for its Retry-After; a refusal stops the polling.
- Asleep, nothing is asked; 3 s after a wake, siren.pp.ua is.
- The region list: once a week with its ETag; a new one replaces the bundled one, a failed try comes again an hour later.
- An answer with a missing or malformed field, or of the wrong shape, is an error; an unknown type is "Other alert".
- alerts.in.ua, with the person's token only: once siren.pp.ua has had no good answer for 30 s, every 20 s with
  If-Modified-Since, until siren.pp.ua gives 3 good answers in a row. Crimea's 29 and Sevastopol's 30 are Crimea, 9999.
- The token is read once per start; a refused read shows "Try again" and siren.pp.ua serves alone. A 401 marks it refused.
- While siren.pp.ua serves, the token is checked every 15 minutes, and at once when saved.
- Release builds hide alerts.in.ua until it is released (`fallbackIsReleased`); debug builds offer it, and "Use alerts.in.ua".

## The map, the tab and the widgets
- A raion is filled with the strongest air alert on it or its oblast; a hromada's or Kharkiv's or Zaporizhzhia's hatches it.
- Raions the official tree lacks take their oblast's alerts; Sevastopol takes Crimea's, the Chornobyl zone Kyiv oblast's.
- The tab: the map; the hromada's status, level, duration and badges; the active alerts, newest first, those of a day last.
- Always at the bottom: the source and how long ago it answered, that this isn't an official warning system, the map's credit.
- Before a hromada is chosen, "Choose your hromada"; the picker finds uk and en names, any case, any of ʼ ' ’, in uk order.
- English names: the source's, or the official 2010 transliteration.
- `airalerts.status`: the hromada's icon, name and status, Small stacked. `airalerts.map`: Wide adds the status, Full raions.

## Notch and notifications (both off at first)
- In the notch, priority 25: the megaphone in the level's colour and how long the alert has run; No data adds "?".
- An alert ends only on live data: Delayed and No data never clear it, flash green, nor post an end.
- The first answer only tells what is seen; then each new alert alarms the notch, and the last one's end flashes it green.
- Notifications: `airalerts.start` with the level, `airalerts.end`, for the hromada only. Turning them on opens the
  Notifications page while macOS hasn't allowed them; the need is optional, never a yellow mark.

## QA (a run with `--qa-features airalerts`; copy Fixtures/*.json, and a calm.json holding `[]`, into its fixtures/)
- `airalerts hromada id=1060 notch=on notify=on`, then `sim internet url=https://siren.pp.ua/api/v3/alerts file=calm.json
  headers=X-Snapshot-Age: 1`: state `airalerts` reads live, calm.
- Start: the same url with `file=siren-alerts-1.json`: Poltava under a yellow alert, the notch alarms, `airalerts.start` logged.
- End: back to `file=calm.json`: one green flash, `airalerts.end` logged.
- Delayed and No data: `sim internet clear`: Delayed after 30 s, No data after 3 min, the alert kept, no end.
- Sleep: `sim sleep` stops the requests; `sim wake` asks 3 s later.
- Fallback: `airalerts token=test`, `sim internet url=https://api.alerts.in.ua/ file=alerts-in-ua-active.json` with siren.pp.ua
  unscripted: alerts.in.ua serves 30 s on; script siren.pp.ua again and it takes over after 3 answers.
