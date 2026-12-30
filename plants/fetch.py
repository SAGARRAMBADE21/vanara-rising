"""Fetches the leaf cut-outs of Poly Haven (CC0) that belong to the scanned plants in ../sources/models: python plants/fetch.py"""
import json
import os
import urllib.request

HOME = "../sources/models"
HEAD = {"User-Agent": "game-asset-fetcher/1.0"}
total = 0
for name in "anthurium_botany_01 calathea_orbifolia_01 fern_02 shrub_01 shrub_02 shrub_03 shrub_04 shrub_sorrel_01".split():
    out = f"{HOME}/{name}/textures/{name}_alpha_2k.png"
    if not os.path.exists(out):
        files = json.load(urllib.request.urlopen(urllib.request.Request(f"https://api.polyhaven.com/files/{name}", headers=HEAD), timeout=30))
        data = urllib.request.urlopen(urllib.request.Request(files["Alpha"]["2k"]["png"]["url"], headers=HEAD), timeout=30).read()
        open(out, "wb").write(data)
        total += len(data)
print("%.2f MB" % (total / 1e6))
