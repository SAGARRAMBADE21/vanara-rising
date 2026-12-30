"""Measures the stems of every tree model: where each one stands and how thick it is. Reads Saved/trunks.json (made by unreal/trunks.py in the editor)
and writes plants/trunks.json: for each kind and model a list of [x, y, radius] in centimetres, for a tree of size 1."""
import json

import numpy as np
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

HEIGHT = {"alder": 100, "oak": 100, "bamboo": 100, "cherry": 40, "banana": 40, "pachira": 40}      # where the stem is free of leaves
THINNEST = 5


def stems(points, height):
    ring = points[abs(points[:, 2] - height) < 14][:, :2]
    count, group = connected_components(cKDTree(ring).sparse_distance_matrix(cKDTree(ring), 9), False)
    found = []
    for g in range(count):
        p = ring[group == g]
        size = float((p.max(0) - p.min(0)).max() / 2)
        if len(p) > 4 and size > 2.5:
            found.append([round(float(v), 1) for v in (p.max(0) + p.min(0)) / 2] + [round(max(size, THINNEST), 1)])
    return sorted(found, key=lambda s: -s[2])[:3]


table = {kind: [stems(np.array(m), HEIGHT[kind]) for m in models] for kind, models in json.load(open("Saved/trunks.json")).items()}
json.dump(table, open("plants/trunks.json", "w"))
print({k: [len(m) for m in v] for k, v in table.items()})
