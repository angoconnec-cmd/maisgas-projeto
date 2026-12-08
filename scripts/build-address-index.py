#!/usr/bin/env python3
"""Generate the public ODbL road index from a Geofabrik Angola OSM extract.

Install python-osmium, then run: python3 scripts/build-address-index.py angola.osm.pbf
Only public road names and line segments are included; no customer locations.
"""
import argparse
import gzip
import json
from itertools import pairwise
from pathlib import Path

import osmium

REGIONS = {
    "namibe": (-15.32, 12.02, -15.10, 12.25),
    "luanda": (-9.10, 12.95, -8.69, 13.57),
}
ROAD_TYPES = {
    "trunk", "primary", "secondary", "tertiary", "unclassified",
    "residential", "living_street",
}

class RoadIndex(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.roads = {key: [] for key in REGIONS}

    def way(self, way):
        name = (way.tags.get("name:pt") or way.tags.get("name") or "").strip()
        if not name or len(name) > 140 or way.tags.get("highway") not in ROAD_TYPES:
            return
        for a, b in pairwise(way.nodes):
            if not a.location.valid() or not b.location.valid():
                continue
            for key, (south, west, north, east) in REGIONS.items():
                if (
                    max(a.lat, b.lat) < south or min(a.lat, b.lat) > north
                    or max(a.lon, b.lon) < west or min(a.lon, b.lon) > east
                ):
                    continue
                coords = tuple(round(v * 100000) for v in (a.lat, a.lon, b.lat, b.lon))
                if coords[:2] != coords[2:]:
                    self.roads[key].append((name, *coords))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("extract", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    output = root / "MaisGas_Projeto_Atualizado/assets/address"
    output.mkdir(parents=True, exist_ok=True)
    handler = RoadIndex()
    handler.apply_file(str(args.extract), locations=True, idx="flex_mem")
    for key, rows in handler.roads.items():
        rows = sorted(set(rows))
        if not rows:
            raise SystemExit(f"Empty road index: {key}")
        names = sorted({row[0] for row in rows})
        indexes = {value: i for i, value in enumerate(names)}
        segments = [[indexes[row[0]], *row[1:]] for row in rows]
        data = {"version": 1, "names": names, "segments": segments}
        raw = (json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n").encode()
        (output / f"{key}.json.gz").write_bytes(gzip.compress(raw, mtime=0))
        print(key, len(names), "names,", len(segments), "segments")

if __name__ == "__main__":
    main()
