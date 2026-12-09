#!/usr/bin/env python3
"""Prepare the small offline Namibe overview from public map data.

Usage: python scripts/build-namibe-overview.py angola.osm.pbf AGO-ADM1.geojson
Requires osmium and Shapely 2. No private or realtime points are included.
"""
import json
import sys
from pathlib import Path

import osmium
from shapely.geometry import LineString, Point, shape
from shapely.prepared import prep


def integer_coordinates(coords):
    return [[round(lat * 1e5), round(lon * 1e5)] for lon, lat in coords]


class Overview(osmium.SimpleHandler):
    def __init__(self, region):
        super().__init__()
        self.region = region
        self.fast_region = prep(region)
        self.roads = []
        self.places = []

    def node(self, node):
        if not node.location.valid() or node.tags.get("place") not in {"city", "town"}:
            return
        name = node.tags.get("name:pt") or node.tags.get("name")
        if not name or not self.fast_region.covers(Point(node.lon, node.lat)):
            return
        self.places.append(["Tômbwa" if name == "Tômbua" else name, *integer_coordinates([(node.lon, node.lat)])[0]])

    def way(self, way):
        kind = way.tags.get("highway")
        if kind not in {"trunk", "primary", "secondary"}:
            return
        coords = [(node.lon, node.lat) for node in way.nodes if node.location.valid()]
        if len(coords) < 2:
            return
        line = LineString(coords)
        if not self.fast_region.intersects(line):
            return
        clipped = line.intersection(self.region)
        for part in getattr(clipped, "geoms", [clipped]):
            if part.geom_type == "LineString" and part.length > .001:
                coords = integer_coordinates(part.simplify(.0006).coords)
                self.roads.append([0 if kind == "secondary" else 1, coords])


def main():
    dataset = json.loads(Path(sys.argv[2]).read_text())
    feature = next(f for f in dataset["features"] if f["properties"]["shapeISO"] == "AO-NAM")
    overview = Overview(shape(feature["geometry"]).simplify(.00025, preserve_topology=True))
    overview.apply_file(sys.argv[1], locations=True, idx="flex_mem")
    assert len(overview.roads) > 10 and len(overview.places) > 1
    root = Path(__file__).resolve().parents[1] / "MaisGas_Projeto_Atualizado/assets/address"
    data = {"roads": sorted(overview.roads), "places": sorted(overview.places)}
    (root / "namibe-overview.json").write_text(
        json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8"
    )
    print(len(overview.roads), 'roads', overview.places)


if __name__ == "__main__":
    main()
