"""Fetches the photo-scanned ground surfaces (Poly Haven, CC0) into Games/sources/polyhaven."""
import hashlib, json, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SURFACES = """rock_face_03 cliff_side mossy_rock aerial_grass_rock brown_mud_leaves_01 forrest_ground_01
leafy_grass sparse_grass ganges_river_pebbles coast_sand_rocks_02 red_mud_stones""".split()
MAPS = {"Diffuse": "color", "nor_dx": "normal", "arm": "arm", "Displacement": "height"}
OUT = Path(__file__).resolve().parents[2] / "sources" / "polyhaven"


def read(url):
    request = urllib.request.Request(url, headers={"User-Agent": "game-asset-fetcher/1.0"})
    return urllib.request.urlopen(request, timeout=60).read()


def fetch(job):
    path, entry = job
    if not path.exists() or hashlib.md5(path.read_bytes()).hexdigest() != entry["md5"]:
        data = read(entry["url"])
        assert hashlib.md5(data).hexdigest() == entry["md5"], path.name
        path.write_bytes(data)
    return path.stat().st_size


OUT.mkdir(parents=True, exist_ok=True)
jobs = []
for name in SURFACES:
    files = json.loads(read(f"https://api.polyhaven.com/files/{name}"))
    jobs += [(OUT / f"{name}_{short}.jpg", files[key]["4k"]["jpg"]) for key, short in MAPS.items()]
with ThreadPoolExecutor(6) as pool:
    sizes = list(pool.map(fetch, jobs))
print(len(sizes), "files,", round(sum(sizes) / 1e6), "MB")
