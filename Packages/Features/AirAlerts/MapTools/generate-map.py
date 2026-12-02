#!/usr/bin/env python3
"""Draws Air Alerts' map of Ukraine from OCHA's boundaries and links its shapes to the official alert regions.

Usage: MapTools/generate-map.py <ukr_admin2.geojson> <regions.json>

  ukr_admin2.geojson  the raion layer of COD-AB Ukraine v05, inside ukr_admin_boundaries.geojson.zip
                      from https://data.humdata.org/dataset/cod-ab-ukr
  regions.json        the official region tree the feature bundles: Sources/Resources/regions.json

Writes into Sources/Resources/Map/:
  ukraine.topojson  the 139 raion-level shapes, projected and simplified by mapshaper, which Node's npx runs
  crosswalk.json    the official region each shape stands for, matched by Ukrainian name within the oblast
  ATTRIBUTION.txt   the credit the dataset's licence asks for
"""
import json
import subprocess
import sys
from pathlib import Path

MAPSHAPER = "mapshaper@0.7.101"
# Lambert conformal conic fitted to Ukraine: its scale stays within 0.15% from 44.4°N to 52.4°N.
PROJECTION = "+proj=lcc +lat_1=45.7 +lat_2=51 +lat_0=48.4 +lon_0=31.2 +datum=WGS84 +units=m +no_defs"
# Detail for a map up to 800 px wide, on a grid of 4000 steps a side: about 85 KB.
RESOLUTION = "800x520"
QUANTIZATION = "4000"

# Raions the official tree still calls by their names from before 2024; COD-AB has the new ones.
RENAMED = {
    "Володимир-Волинський": "Володимирський",
    "Красноградський": "Берестинський",
    "Сєвєродонецький": "Сіверськодонецький",
}
# Cities the official tree keeps apart from their raion: the oblast and the raion they lie in.
CITIES = {
    "м. Харків та Харківська територіальна громада": ("Харківська", "Харківський"),
    "м. Запоріжжя та Запорізька територіальна громада": ("Запорізька", "Запорізький"),
}
# Sevastopol has no region in the official tree: Crimea's alerts cover it, as on map.ukrainealarm.com.
SEVASTOPOL, CRIMEA = "UA85", "Автономна Республіка Крим"
TEST_REGION = "0"

ATTRIBUTION = (
    'Map data: "Ukraine – Subnational Administrative Boundaries" (COD-AB, version 05, valid 1 September 2025) '
    'by the State Scientific Production Enterprise "Kartographia" and OCHA Ukraine, published by OCHA on the '
    "Humanitarian Data Exchange, https://data.humdata.org/dataset/cod-ab-ukr. Licensed under CC BY 3.0 IGO, "
    "https://creativecommons.org/licenses/by/3.0/igo/. Simplified and reprojected for Vortex; no endorsement by OCHA "
    "or the United Nations is implied.\n"
)


def fail(message):
    sys.exit(f"error: {message}")


def plain(name):
    """The name with one apostrophe: the official tree writes ’, COD-AB '."""
    return name.replace("’", "'").replace("ʼ", "'")


def crosswalk(features, states):
    """The official region of each shape (its raion, or its oblast when the tree has no raion for it) and the shape
    each separate city lies in."""
    oblast_codes = {}
    shape_codes = {}
    for feature in features:
        fields = feature["properties"]
        oblast_codes[plain(fields["adm1_name1"])] = fields["adm1_pcode"]
        shape_codes[(fields["adm1_pcode"], plain(fields["adm2_name1"]))] = fields["adm2_pcode"]

    def shape(oblast_code, raion):
        code = shape_codes.get((oblast_code, RENAMED.get(raion, raion)))
        return code or fail(f"no shape for {raion} in {oblast_code}")

    shapes, cities, oblast_regions = {}, {}, {}
    for state in states:
        region, name = state["regionId"], state["regionName"]
        if region == TEST_REGION:
            continue
        if name in CITIES:
            oblast, raion = CITIES[name]
            cities[region] = shape(oblast_codes[oblast], raion)
            continue
        oblast_code = oblast_codes.get(plain(name).removeprefix("м. ").removesuffix(" область"))
        if not oblast_code:
            fail(f"no oblast for {name}")
        oblast_regions[oblast_code] = region
        for district in state.get("regionChildIds") or []:
            code = shape(oblast_code, plain(district["regionName"]).removesuffix(" район"))
            if code in shapes:
                fail(f"{code} matches two raions")
            shapes[code] = district["regionId"]

    oblast_regions[SEVASTOPOL] = oblast_regions[oblast_codes[CRIMEA]]
    for feature in features:
        fields = feature["properties"]
        shapes.setdefault(fields["adm2_pcode"], oblast_regions[fields["adm1_pcode"]])
    return {"shapes": shapes, "cities": cities}


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__.strip())
    admin2, regions = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    out = Path(__file__).resolve().parent.parent / "Sources/Resources/Map"
    out.mkdir(parents=True, exist_ok=True)

    with open(admin2, encoding="utf-8") as file:
        features = json.load(file)["features"]
    with open(regions, encoding="utf-8") as file:
        states = json.load(file)["states"]
    with open(out / "crosswalk.json", "w", encoding="utf-8") as file:
        json.dump(crosswalk(features, states), file, ensure_ascii=False, indent=1, sort_keys=True)
        file.write("\n")

    subprocess.run(
        [
            "npx", "--yes", MAPSHAPER,
            "-i", str(admin2), "snap",
            "-proj", PROJECTION,
            "-simplify", f"resolution={RESOLUTION}", "keep-shapes",
            "-rename-layers", "raions",
            "-o", "format=topojson", "id-field=adm2_pcode", "drop-table", f"quantization={QUANTIZATION}",
            "fix-geometry", str(out / "ukraine.topojson"),
        ],
        check=True,
    )
    (out / "ATTRIBUTION.txt").write_text(ATTRIBUTION, encoding="utf-8")


if __name__ == "__main__":
    main()
