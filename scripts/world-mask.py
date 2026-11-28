#!/usr/bin/env python3
"""Make the clock's world map: one pixel a dot, white where there is land.

    curl -LO https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_land.geojson
    python3 -I scripts/world-mask.py ne_110m_land.geojson assets/world-mask.png

Natural Earth is public domain. The grid is equirectangular from 180°W to
180°E and from 84°N to 60°S, the band WorldMap.qml draws; a cell is land
when a quarter of it is, so the smaller islands keep a dot.
"""

import json
import sys

from PIL import Image, ImageDraw

COLS, ROWS = 100, 40
NORTH, SOUTH = 84.0, -60.0
FINE = 8


def main(source: str, target: str) -> None:
    width, height = COLS * FINE, ROWS * FINE
    fine = Image.new("L", (width, height), 0)
    draw = ImageDraw.Draw(fine)

    def point(lon: float, lat: float) -> tuple[float, float]:
        return (lon + 180) / 360 * width, (NORTH - lat) / (NORTH - SOUTH) * height

    with open(source, encoding="utf-8") as file:
        features = json.load(file)["features"]
    for feature in features:
        geometry = feature["geometry"]
        polygons = geometry["coordinates"] if geometry["type"] == "MultiPolygon" else [geometry["coordinates"]]
        for rings in polygons:
            draw.polygon([point(lon, lat) for lon, lat in rings[0]], fill=255)
            for hole in rings[1:]:
                draw.polygon([point(lon, lat) for lon, lat in hole], fill=0)

    mask = Image.new("L", (COLS, ROWS), 0)
    pixels = fine.load()
    for row in range(ROWS):
        for col in range(COLS):
            land = sum(pixels[col * FINE + x, row * FINE + y] > 0 for x in range(FINE) for y in range(FINE))
            if land >= FINE * FINE / 4:
                mask.putpixel((col, row), 255)
    mask.save(target, optimize=True)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
