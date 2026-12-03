# Map tools

`generate-map.py` makes the map in `Sources/Resources/Map/` from OCHA's administrative boundaries of Ukraine. The app
never runs it: run it only when the boundaries or the official region tree change.

1. Download `ukr_admin_boundaries.geojson.zip` (84 MB) from https://data.humdata.org/dataset/cod-ab-ukr into an empty
   folder outside the repository, and unzip `ukr_admin2.geojson` and `ukr_admincapitals.geojson` from it.
2. From the repository's root:
   `python3 -I Packages/Features/AirAlerts/MapTools/generate-map.py <folder> Packages/Features/AirAlerts/Sources/Resources/regions.json`.
   Node's `npx` fetches mapshaper 0.7.101 for it.
3. Run the feature's tests. They check that every official raion has one shape, that every shape stands for an
   official region, that the map names its 26 cities, each inside the map, and that the map file stays at or under 100 KB.
4. If a city's name moved, look at the tab's map and the Map widget at 4×2, in uk and en: no name may meet another
   name or dot. A name goes right of its dot; `LABEL_SIDES` gives another side to those that would meet there.
5. Delete the download and npx's copy of mapshaper.

What it writes:
- `ukraine.topojson`, with two objects on one grid:
  - `raions`: the 139 raion-level shapes (136 raions, Kyiv, Sevastopol and the Chornobyl zone). Each one's id is its
    COD-AB P-code; the first four characters are its oblast's.
  - `capitals`: the 26 cities the map names, COD-AB's capitals of levels 0 and 1: Kyiv, the other oblast centres,
    Simferopol and Sevastopol. Each is a point with its Ukrainian `name` and the `side` of its dot its name goes on.
  - Projected with Lambert conformal conic: standard parallels 45.7°N and 51°N, centre 48.4°N 31.2°E.
  - The raions simplified for a map 800 px wide, on a grid of 4000 steps a side; the capitals don't change them.
- `crosswalk.json`:
  - `shapes`: the official region each shape stands for, matched by Ukrainian name within the oblast. A shape the
    official tree has no raion for takes its oblast's region: Crimea's raions and Sevastopol take Crimea, occupied
    Luhansk's four take Luhansk oblast, the Chornobyl zone takes Kyiv oblast.
  - `cities`: Kharkiv and Zaporizhzhia, which the official tree keeps apart from their raions, by the shape they lie in.
- `ATTRIBUTION.txt`: the credit the dataset's licence, CC BY 3.0 IGO, asks for.

When the official tree and COD-AB name a raion differently, as after a renaming, add the pair to `RENAMED`.
