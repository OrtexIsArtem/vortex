# Data

The feature keeps no tables.

| What | Where | How long |
| --- | --- | --- |
| Settings | `DataFolder/airalerts.json` | Until Erase Data |
| The region list of the last weekly check, as served | `DataFolder/AirAlerts/regions.json` | Replaced when a check brings a new one; until Erase Data |
| That check's ETag and time | `DataFolder/AirAlerts/regions-check.json` | Written once its list is, so a 304 never keeps an older one; until Erase Data |
| Snapshots | memory only | Never saved: a start shows No data until the first answer |

Bundled, and read once off the main thread at the start:
- `Resources/regions.json`: the official region tree, `GET https://siren.pp.ua/api/v3/regions` as served on 2026-12-02; 1,605 places once the test region 0 is dropped. The saved list replaces it once a check brings one; a list a check brings while the start still reads them stays.
- The region list is checked weekly, with its ETag, and an hour after a failed try.
- An alert on an id the tree lacks checks it at once, at most hourly.
- A list that names an id twice is turned down, as its lineages could loop: the tree in use stays.
- Known limit: a raion siren.pp.ua renumbers after the map was made reaches the area once the list is refreshed, but its shape reads unknown, never calm, until `MapTools/` makes the map again.
- `Resources/Map/ukraine.topojson`: 139 raion-level shapes of OCHA's COD-AB Ukraine v05 (CC BY 3.0 IGO), projected and simplified by `MapTools/generate-map.py`, and the 26 cities the map names, as points on the same grid, each with its Ukrainian name and the side its name goes; a test keeps it at or under 100 KB.
- `Resources/Map/crosswalk.json`: the official region each shape stands for, and the shape Kharkiv and Zaporizhzhia lie in, whose raions `RegionTree.cities` repeats; tests check every official raion has one shape, every shape a region, and the two tables agree.
- Raions the official tree lacks stand for their oblast and take its alerts, as Sevastopol Crimea's and the Chornobyl zone Kyiv oblast's.
- Tests check every place, hromada, raion or oblast, is outlined in its own oblast, by that oblast's KATOTTH code, and each city the map names lies in its place's outline.
- `Resources/Map/ATTRIBUTION.txt`: the map's credit, for the third-party notices.
- `Resources/Catalog/`: the catalog's still and looping clip, from QA snapshots, until the rig records them.
