#!/usr/bin/env python3
"""Make the clock's city list: every city of 50,000 people or more, its time
zone and place, and the names it goes by today, so "Kiev" or "Θεσσαλονίκη"
finds its city.

    curl -LO https://download.geonames.org/export/dump/cities15000.zip
    curl -LO https://download.geonames.org/export/dump/countryInfo.txt
    curl -LO https://download.geonames.org/export/dump/alternateNamesV2.zip
    python3 -I scripts/world-cities.py cities15000.zip countryInfo.txt alternateNamesV2.zip assets/map/cities.tsv

GeoNames (geonames.org) is CC BY 4.0. One city a line: name, country, zone,
latitude, longitude, population, then its names folded for search (no
accents, lower case) joined by "|". Other names keep to the Latin, Greek and
Cyrillic scripts, which keeps the file under two megabytes.

Only names in use today: one GeoNames marks historic in any language is left
out (Leningrad, Byzantium, Ceylon), and so is one in GONE, old names it does
not mark (Londinium, New Amsterdam), unless it is in STILL_USED: an old name
people still say (Constantinople, Bombay, Saigon).
"""

import io
import re
import sys
import unicodedata
import zipfile

FLOOR = 50000
WRITTEN = re.compile(r"[A-Za-zÀ-ɏͰ-Ͽἀ-῿Ѐ-ӿ' .\-]+")
# Old names still in everyday use, folded. Add to it here and run again.
STILL_USED = {"constantinople", "κωνσταντινουπολη", "bombay", "calcutta", "madras", "bangalore", "saigon", "peking", "kiev"}
# Old names GeoNames does not mark historic anywhere, folded.
GONE = {"londinium", "eboracum", "aelia capitolina", "new amsterdam", "leopoldville", "konigsberg", "frunze",
        "adrianople", "tiflis", "dacca", "batavia", "edo"}


def fold(text: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", text) if not unicodedata.combining(c)).lower().strip()


def historic_names(alternate_zip: str, ids: set) -> dict:
    """For each city, the folded names only ever marked historic."""
    historic, current = {}, {}
    with zipfile.ZipFile(alternate_zip) as archive:
        for line in io.TextIOWrapper(archive.open("alternateNamesV2.txt"), encoding="utf-8"):
            f = line.rstrip("\n").split("\t")
            if f[1] not in ids:
                continue
            target = historic if len(f) > 7 and f[7] == "1" else current
            target.setdefault(f[1], set()).add(fold(f[3]))
    return {gid: (names | GONE) - STILL_USED for gid, names in historic.items()}


def main(cities_zip: str, country_info: str, alternate_zip: str, target: str) -> None:
    countries = {}
    with open(country_info, encoding="utf-8") as file:
        for line in file:
            if not line.startswith("#"):
                fields = line.rstrip("\n").split("\t")
                countries[fields[0]] = fields[4]

    cities = []
    with zipfile.ZipFile(cities_zip) as archive:
        for line in io.TextIOWrapper(archive.open("cities15000.txt"), encoding="utf-8"):
            f = line.rstrip("\n").split("\t")
            # A section of a city (PPLX: Dhārāvi, East New York) is not one.
            if int(f[14] or 0) >= FLOOR and f[7] != "PPLX":
                cities.append(f)
    old = historic_names(alternate_zip, {f[0] for f in cities})

    rows = []
    for f in cities:
        population = int(f[14])
        names = [fold(f[1]), fold(f[2])]
        for other in f[3].split(","):
            # Codes (IST, LED), numbers and links are not names anyone types.
            if other and WRITTEN.fullmatch(other) and not re.fullmatch(r"[A-Z]{2,4}", other):
                names.append(fold(other))
        gone = old.get(f[0], GONE)
        keys = list(dict.fromkeys(name for name in names if len(name) > 1 and (name not in gone or name == names[0])))
        rows.append((population, "\t".join([f[1], countries.get(f[8], f[8]), f[17], f"{float(f[4]):.2f}",
                                             f"{float(f[5]):.2f}", str(population), "|".join(keys)])))

    rows.sort(key=lambda row: -row[0])
    with open(target, "w", encoding="utf-8") as out:
        out.write("# Cities from GeoNames (geonames.org), CC BY 4.0. Made by scripts/world-cities.py.\n")
        for _, row in rows:
            out.write(row + "\n")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4])
