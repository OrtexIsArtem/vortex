#!/usr/bin/env python3
"""Draws Air Alerts' map of Ukraine from OCHA's boundaries, links its shapes to the official alert regions, and places
the cities the map names.

Usage: MapTools/generate-map.py <folder> <regions.json>

  folder        ukr_admin2.geojson, the raions, and ukr_admincapitals.geojson, the capitals, of COD-AB Ukraine v05,
                unzipped from ukr_admin_boundaries.geojson.zip at https://data.humdata.org/dataset/cod-ab-ukr
  regions.json  the official region tree the feature bundles: Sources/Resources/regions.json

Writes into Sources/Resources/Map/:
  ukraine.topojson  the 139 raion-level shapes, projected and simplified by mapshaper, which Node's npx runs, and the
                    26 capitals on the same grid, each with its Ukrainian name and the side of its dot its name goes on
  crosswalk.json    the official region each shape stands for, matched by Ukrainian name within the oblast
  ATTRIBUTION.txt   the credit the dataset's licence asks for
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

MAPSHAPER = "mapshaper@0.7.101"
# Lambert conformal conic fitted to Ukraine: its scale stays within 0.15% from 44.4°N to 52.4°N.
PROJECTION = "+proj=lcc +lat_1=45.7 +lat_2=51 +lat_0=48.4 +lon_0=31.2 +datum=WGS84 +units=m +no_defs"
# Detail for a map up to 800 px wide, on a grid of 4000 steps a side: about 87 KB.
RESOLUTION = "800x520"
QUANTIZATION = "4000"

# The capitals the map names, COD-AB's levels 0 and 1: Kyiv, the oblasts' centres, Simferopol and Sevastopol.
CAPITAL_LEVELS = (0, 1)
# A name goes right of its dot, but for these, whose names would meet another name or dot there on the tab's map or
# the 4×2 widget's, in Ukrainian or in English. Check both after a change.
LABEL_SIDES = {
    "Ужгород": "aboveRight",
    "Івано-Франківськ": "belowRight",
    "Луцьк": "aboveRight",
    "Тернопіль": "below",
    "Хмельницький": "aboveRight",
    "Житомир": "left",
    "Кропивницький": "belowRight",
    "Херсон": "belowRight",
    "Сімферополь": "aboveRight",
    "Дніпро": "aboveRight",
    "Запоріжжя": "belowRight",
    "Луганськ": "left",
}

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


def capitals(places):
    """The capitals as points, each with its Ukrainian name and the side of its dot its name goes on."""
    chosen = [place for place in places if place["properties"]["adm_p_lvl"] in CAPITAL_LEVELS]
    names = [place["properties"]["name_1"] for place in chosen]
    if unknown := sorted(set(LABEL_SIDES) - set(names)):
        fail(f"LABEL_SIDES names no capital: {', '.join(unknown)}")
    return {
        "type": "FeatureCollection",
        "features": [
            {
                "type": "Feature",
                "geometry": place["geometry"],
                "properties": {"name": name, "side": LABEL_SIDES.get(name, "right")},
            }
            for place, name in zip(chosen, names)
        ],
    }


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__.strip())
    folder, regions = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    admin2 = folder / "ukr_admin2.geojson"
    out = Path(__file__).resolve().parent.parent / "Sources/Resources/Map"
    out.mkdir(parents=True, exist_ok=True)

    with open(admin2, encoding="utf-8") as file:
        features = json.load(file)["features"]
    with open(folder / "ukr_admincapitals.geojson", encoding="utf-8") as file:
        places = json.load(file)["features"]
    with open(regions, encoding="utf-8") as file:
        states = json.load(file)["states"]
    with open(out / "crosswalk.json", "w", encoding="utf-8") as file:
        json.dump(crosswalk(features, states), file, ensure_ascii=False, indent=1, sort_keys=True)
        file.write("\n")

    with tempfile.TemporaryDirectory() as temp:
        points, output = Path(temp) / "capitals.geojson", Path(temp) / "ukraine.topojson"
        points.write_text(json.dumps(capitals(places), ensure_ascii=False), encoding="utf-8")
        subprocess.run(
            [
                "npx", "--yes", MAPSHAPER,
                # One dataset: the capitals take the raions' projection and grid, and the raions' arcs stay as they are
                # without them.
                "-i", str(admin2), str(points), "combine-files", "snap",
                "-rename-layers", "raions,capitals",
                "-proj", PROJECTION, "target=*",
                "-simplify", f"resolution={RESOLUTION}", "keep-shapes", "target=raions",
                "-filter-fields", "adm2_pcode", "target=raions",
                "-o", "format=topojson", "target=*", "id-field=adm2_pcode", f"quantization={QUANTIZATION}",
                "fix-geometry", str(output),
            ],
            check=True,
        )
        topology = json.loads(output.read_text(encoding="utf-8"))
    # A raion's P-code is its id: the copy mapshaper keeps in its fields goes, as the capitals keep theirs.
    for raion in topology["objects"]["raions"]["geometries"]:
        del raion["properties"]
    (out / "ukraine.topojson").write_text(
        json.dumps(topology, ensure_ascii=False, separators=(",", ":")), encoding="utf-8"
    )
    (out / "ATTRIBUTION.txt").write_text(ATTRIBUTION, encoding="utf-8")


if __name__ == "__main__":
    main()
