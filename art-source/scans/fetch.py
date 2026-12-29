"""Fetches the scanned pieces the game is built from. All are CC0 (polyhaven.com, ambientcg.com).
python fetch.py <folder> [--size]     --size only adds up what would be fetched"""
import json, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HEAD = {"User-Agent": "game-asset-fetcher/1.0"}
TEXTURES = """forrest_ground_01 forest_leaves_04 forest_leaves_02 dry_decay_leaves brown_mud_leaves_01 forest_ground_04 rocky_trail_02 ganges_river_pebbles river_small_rocks
 rock_face_03 mossy_rock aerial_rocks_02 cliff_side snow_02 coast_sand_01 monastery_stone_floor rabdentse_ruins_wall old_sandstone_02
 bark_brown_02 bark_willow japanese_camphor_bark palm_tree_bark pine_bark""".split()
MODELS = """rock_face_01 rock_face_02 namaqualand_cliff_01 namaqualand_cliff_02 mountainside rock_moss_set_01 rock_moss_set_02 boulder_01 namaqualand_boulder_03 namaqualand_boulder_05
 fern_02 shrub_01 shrub_02 shrub_03 shrub_04 shrub_sorrel_01 nettle_plant weed_plant_02 anthurium_botany_01 calathea_orbifolia_01 pachira_aquatica_01 periwinkle_plant grass_bermuda_01 moss_01 didelta_spinosa
 jacaranda_tree island_tree_02 fir_sapling root_cluster_01 tree_stump_01 tree_stump_02 dead_tree_trunk dead_tree_trunk_02 bark_debris_01 dry_branches_medium_01 single_root""".split()
LEAVES = "LeafSet004 LeafSet005 LeafSet011 LeafSet014 LeafSet017 LeafSet020 LeafSet022 LeafSet023 LeafSet024 Foliage001 Foliage006".split()


def read(url):
    return json.loads(urllib.request.urlopen(urllib.request.Request(url, headers=HEAD), timeout=40).read())


def plan(out):
    jobs = []
    def one(kind, name):
        f = read(f"https://api.polyhaven.com/files/{name}")
        if kind == "textures":
            got = []
            for part in ("Diffuse", "nor_gl", "arm", "Displacement"):
                if part in f:
                    e = f[part]["2k"]["jpg"]
                    got.append((e["url"], out / kind / name / f"{part}.jpg", e["size"]))
            return got
        g = f["gltf"]["2k"]["gltf"]
        return [(g["url"], out / kind / name / f"{name}.gltf", g["size"])] + [(e["url"], out / kind / name / p, e["size"]) for p, e in g["include"].items()]
    with ThreadPoolExecutor(8) as pool:
        for part in pool.map(lambda a: one(*a), [("textures", t) for t in TEXTURES] + [("models", m) for m in MODELS]):
            jobs += part
    for name in LEAVES:
        jobs.append((f"https://ambientcg.com/get?file={name}_2K-JPG.zip", out / "leaves" / f"{name}.zip", 0))
    return jobs


def get(job):
    url, path, size = job
    assert ".." not in path.parts, path
    if path.exists() and (not size or path.stat().st_size == size):
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    for again in range(4):
        try:
            path.write_bytes(urllib.request.urlopen(urllib.request.Request(url, headers=HEAD), timeout=120).read())
            return
        except OSError as error:
            print(path.name, error)
    raise SystemExit(f"could not fetch {url}")


if __name__ == "__main__":
    out = Path(sys.argv[1]).resolve()
    jobs = plan(out)
    print(len(jobs), "files", round(sum(j[2] for j in jobs) / 1e6), "MB")
    if "--size" in sys.argv:
        by = {}
        for _, p, s in jobs:
            by[p.relative_to(out).parts[1]] = by.get(p.relative_to(out).parts[1], 0) + s / 1e6
        print(", ".join(f"{k} {v:.0f}" for k, v in sorted(by.items(), key=lambda e: -e[1])))
        sys.exit()
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(get, jobs))
    print("done")
