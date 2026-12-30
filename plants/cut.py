"""Prepares the scanned models of Poly Haven (../sources/models) for the game: every plant or stone gets its own middle point instead of
standing in a row, and leaves on a black background get a cut-out. Writes <name>_game.gltf next to each model."""
import glob
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage as nd

HOME = "../sources/models"
BLACK = ("nettle_plant", "periwinkle_plant", "weed_plant_02")      # pictures whose background is plain black
for file in sorted(glob.glob(HOME + "/*/*.gltf")):
    folder, name = os.path.dirname(file), os.path.basename(file)[:-5]
    if name.endswith("_game"):
        continue
    d = json.load(open(file))
    for i in d["scenes"][0]["nodes"]:
        t = d["nodes"][i].get("translation")
        if t:
            d["nodes"][i]["translation"] = [0, t[1], 0]
    colour = d["images"][d["textures"][d["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]]
    alpha = glob.glob(f"{folder}/textures/{name}_alpha_2k.png")
    if name in BLACK or alpha:
        picture = Image.open(os.path.join(folder, colour["uri"])).convert("RGB")
        rgb = np.asarray(picture).astype(np.float32)
        if alpha:
            cut = np.asarray(Image.open(alpha[0]).convert("L").resize(picture.size)).astype(np.float32) / 255
        else:
            cut = np.clip((nd.gaussian_filter(rgb.max(2), 0.7) - 10) / 14, 0, 1)
            cut = np.maximum(cut, nd.binary_fill_holes(cut > 0.5))            # dark spots inside a leaf stay
        near = nd.distance_transform_edt(cut < 0.9, return_distances=False, return_indices=True)
        rgb = rgb[near[0], near[1]]                                          # leaf colour runs over the edge, so no dark rim shows
        out = os.path.join("textures", name + "_cut.png")
        Image.fromarray(np.dstack([rgb, cut * 255]).astype(np.uint8), "RGBA").save(os.path.join(folder, out))
        colour.update(uri=out.replace("\\", "/"), mimeType="image/png")
        for m in d["materials"]:
            m.update(alphaMode="MASK", alphaCutoff=0.4, doubleSided=True)
        print(name, "leaf part of the picture: %.2f" % (cut > 0.4).mean())
    json.dump(d, open(f"{folder}/{name}_game.gltf", "w"))
