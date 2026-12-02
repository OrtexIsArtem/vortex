# Data

The feature keeps no tables.

| What | Where | How long |
| --- | --- | --- |
| Settings | `DataFolder/airalerts.json` | Until Erase Data |
| Snapshots | memory only | Never saved: a start shows No data until the first answer |

Bundled, and read once off the main thread at the start:
- `Resources/regions.json`: the official region tree, `GET https://siren.pp.ua/api/v3/regions` as served on 2026-12-02; 1,605 places once the test region 0 is dropped.
- `Resources/Map/ukraine.topojson`: 139 raion-level shapes of OCHA's COD-AB Ukraine v05 (CC BY 3.0 IGO), projected and simplified by `MapTools/generate-map.py`; a test keeps it at or under 100 KB.
- `Resources/Map/crosswalk.json`: the official region each shape stands for; tests check every official raion has one shape, and every shape a region.
- `Resources/Map/ATTRIBUTION.txt`: the map's credit, for the third-party notices.
