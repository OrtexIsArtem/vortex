# Behavior

## Levels
- An air alert is yellow (drones) or red (missiles, ballistics, massed attacks); both levels, no level or an unknown one is red.
- An air alert of 24 hours or more is long running: darker red, and the tab's count leaves it out.
- A fresh air alert outranks a long-running one over the same place; red outranks yellow.
- Other kinds (artillery, street fighting, chemical, radiation, unknown) are badges and list items: never a fill, never yellow.
- A hromada is under the alerts on itself, its raion and its oblast; its duration runs from the earliest alert at its level.
- Kyiv, Kharkiv, Zaporizhzhia and Crimea stand alone in the official tree: only their own alerts cover them.

## Freshness
- Live: the last good answer is at most 30 s old, its snapshot at most 60 s old, with no failure or wake since it.
- Only Live may say "No alert".
- Delayed, up to 3 min: areas under an alert keep it, "as last known"; the others are unknown, grey and hatched.
- No data, older or never loaded: every area is unknown, and every surface says "No data".
- A failed request or being offline never refreshes the age: the data goes Delayed, then No data after 3 min.
- Age is measured on the Mac, on a clock that counts sleep; after a wake, at most Delayed until the next good answer.
- A start shows No data until the first answer: snapshots are never saved.

## Sources
- siren.pp.ua first; alerts.in.ua only with the person's token, once siren.pp.ua has had no good answer for 30 s.
- siren.pp.ua takes over again after 3 good answers in a row.
- An answer with a missing or malformed field, or of the wrong shape, is an error, never a guess.
- A level Vortex doesn't know is red; a type it doesn't know is "Other alert", a badge like the other kinds.
- alerts.in.ua's Crimea (29) and Sevastopol (30) are the official tree's Crimea (9999); its other ids are the official ones.

## The map
- A raion is filled with the strongest air alert on it or its oblast; grey without one.
- An alert on a hromada, or on Kharkiv or Zaporizhzhia, hatches its raion in the alert's colour.
- Raions the official tree lacks take their oblast's alerts: Crimea's and Sevastopol take Crimea's, occupied Luhansk's four
  take Luhansk oblast's, the Chornobyl zone takes Kyiv oblast's.
- The tab's map draws raion and oblast borders; the widgets' map draws oblast borders only, but at Full.

## The tab
- The map; the hromada's icon, name, status, level, duration and other alerts; the active alerts, newest first.
- The list puts alerts of a day or more last, and its count leaves them out.
- Always at the bottom: the source and how long ago it answered, that this isn't an official warning system, the map's credit.
- Before a hromada is chosen, "Choose your hromada"; a click on the chosen one opens the picker again.

## Names and search
- English names: the source's when the tree has one, otherwise the official 2010 transliteration of the Ukrainian name.
- The picker lists every hromada, and Kyiv, Kharkiv, Zaporizhzhia and Crimea, in Ukrainian order, each with its raion and oblast.
- The search matches the Ukrainian and the English name, in any case, with any of ʼ ' ’.

## Widgets
- `airalerts.status`: the hromada's icon, name and status; Small puts the icon above the texts.
- `airalerts.map`: the map; Wide adds the hromada's status beside it, Full the raion borders.
- Both say "No data" rather than "No alert" when the data isn't live.
