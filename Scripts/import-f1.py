#!/usr/bin/env python3
"""Refresh one season from the official Formula 1 schedule. Write only after validating all rounds."""
import argparse
import json
import re
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
NAMES = {"australia": "Australien", "china": "China", "japan": "Japan", "miami": "Miami",
         "canada": "Kanada", "monaco": "Monaco", "barcelona-catalunya": "Barcelona",
         "austria": "Österreich", "great-britain": "Großbritannien", "belgium": "Belgien",
         "hungary": "Ungarn", "netherlands": "Niederlande", "italy": "Italien", "spain": "Spanien",
         "azerbaijan": "Aserbaidschan", "singapore": "Singapur", "united-states": "USA",
         "mexico": "Mexiko", "brazil": "Brasilien", "las-vegas": "Las Vegas", "qatar": "Katar",
         "united-arab-emirates": "Abu Dhabi"}
TYPES = {"Qualifying": "Qualifying", "Race": "Rennen"}
def read(url):
    with urlopen(url, timeout=30) as response:
        return response.read().decode().replace(r'\"', '"')

def utc(local, offset):
    return datetime.fromisoformat(local + offset).astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

def sessions(base, slug):
    url = f"{base}/{slug}"
    html = read(url)
    # The schedule is also present in serialized server components. Ignore standings and results.
    rows = re.findall(r'"startTime":"([^"]+)","endTime":"([^"]+)","gmtOffset":"([^"]+)","state":"[^"]+","sessionType":"([^"]+)"', html)
    found = {}
    for start, end, offset, kind in rows:
        if kind not in TYPES:
            continue
        row = dict(id=f'{base.split("/")[-1]}-{slug}-{kind.lower()}', title=TYPES[kind],
                   meeting=NAMES.get(slug, slug.replace("-", " ").title()), startsAt=utc(start, offset),
                   endsAt=utc(end, offset), source=url)
        if kind in found and found[kind] != row:
            raise ValueError(f"Ambiguous {kind} at {url}")
        found[kind] = row
    if set(found) != set(TYPES):
        raise ValueError(f"Incomplete schedule at {url}")
    return list(found.values())

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("year", type=int)
    year = parser.parse_args().year
    base = f"https://www.formula1.com/en/racing/{year}"
    slugs = sorted(set(re.findall(rf'href="/en/racing/{year}/([a-z-]+)"', read(base))))
    if not slugs:
        raise ValueError("Empty official calendar")
    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = [row for group in pool.map(lambda slug: sessions(base, slug), slugs) for row in group]
    path = ROOT / "Catalog/catalog.json"
    data = json.loads(path.read_text())
    sport = next(s for s in data["sports"] if s["id"] == "f1")
    retained = [e for e in sport["events"] if not e["id"].startswith(f"{year}-")]
    sport["events"] = sorted(retained + rows, key=lambda e: e["startsAt"])
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    print(f"{len(rows)} official sessions from {len(slugs)} rounds")
