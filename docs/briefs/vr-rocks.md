# vr-rocks

Scanned rocks and cliffs, made ready for the game. Space `cliffassets`, Codex. The aim is the rock of Uncharted, Tomb Raider and Horizon Forbidden West: large believable walls, sharp broken edges, moss where water stays. Files: `art-source/scans/rocks/`, `game/models/nature/rocks/`, `docs/rocks.md`.

## Source

CC0 scans from Poly Haven, 2K glTF: `rock_face_01 rock_face_02 namaqualand_cliff_01 namaqualand_cliff_02 mountainside rock_moss_set_01 rock_moss_set_02 boulder_01 namaqualand_boulder_03 namaqualand_boulder_05 tree_stump_01 tree_stump_02 dead_tree_trunk dead_tree_trunk_02 bark_debris_01 single_root root_cluster_01`. Read `art-source/scans/fetch.py`: import its `plan` and `get` and fetch only these into `/tmp/scans/`. Nothing from another site, and no raw scan in the repo.

## What to make

1. `build.py` for Blender (`blender -b --python build.py -- /tmp/scans [id]`), one run for one id or all.
   - Join what belongs together, split sets into single stones, put the origin at the middle of the foot, apply transforms, metres, `-Z` front after export.
   - Close open backs roughly and out of sight, so that no angle shows a hollow shell.
   - Four detail levels as meshes named `<id>_0` to `<id>_3`: about 25 000, 6 000, 1 500 and 350 triangles for a wall, a third of that for a boulder, a sixth for a hand-sized stone. Keep UV seams and the outline. Normals of the lower levels come from level 0.
   - `<id>_hull`: a closed collision mesh, under 400 triangles, never more than 8 cm outside the stone, flat where a foot would stand.
   - GLB without pictures. Pictures as WebP beside it: `<id>_colour`, `<id>_normal` (OpenGL), `<id>_arm`; 2048 for walls, 1024 for boulders, 512 for debris.
2. `cliffs.json`: at least eight cliffs assembled from the scans, the way level artists do it: `{"cliff_wall_a": {"size": [w, h, d], "parts": [["namaqualand_cliff_01", [x, y, z], [yaw, pitch, roll], scale], …]}}`. Walls 20 to 60 m wide, two overhangs, one arch, one stepped shelf that can be climbed, one gorge corner, two rock towers, scree at the foot of each. Scales between 0.6 and 2.2, never the same part in the same turn next to itself, seams hidden by smaller stones, beds of the rock running the same way.
3. `rocks.json`: for each id size, triangles for each level, picture sizes, and what it suits (`wall`, `boulder`, `scree`, `wood`).

All of `game/models/nature/rocks/` stays under 70 MB.

## Looking at it

`look.py` renders each stone and cliff with Cycles on the CPU (960 × 540, 48 samples, denoised, low sun, a 2.1 m figure for scale) from near, from 12 m and from 60 m. Open the pictures and judge them against [quality](../quality.md). Hollow backs, floating parts, stretched pictures, visible repeats and soft melted edges go back to work. A second thread judges the pictures of the first without having built them.

## Tests

`check.py` (Blender or plain Python): triangle limits, names, origin at the foot, no degenerate faces, hull closed and inside its limit, pictures present, total size. This computer places the stones and judges them in the game.
