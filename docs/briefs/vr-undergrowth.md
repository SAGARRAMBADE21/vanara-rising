# vr-undergrowth

The floor of the forest: ferns, shrubs, broad jungle leaves, nettles, roots, sticks, moss and litter, from scans. Space `cliffassets`, Codex. The aim is a ground with no bare lawn anywhere: layers of leaves at knee, hip and head height as in Horizon Forbidden West and The Last of Us. Files: `art-source/scans/undergrowth/`, `game/models/nature/undergrowth/`, `docs/undergrowth.md`.

## Source

CC0 scans from Poly Haven, 2K glTF: `fern_02 shrub_01 shrub_02 shrub_03 shrub_04 shrub_sorrel_01 nettle_plant weed_plant_02 anthurium_botany_01 calathea_orbifolia_01 pachira_aquatica_01 periwinkle_plant grass_bermuda_01 moss_01 didelta_spinosa dry_branches_medium_01 bark_debris_01`. Import `plan` and `get` from `art-source/scans/fetch.py` and fetch only these into `/tmp/scans/`. Nothing from another site, and no raw scan in the repo.

## What to make

1. `build.py` for Blender (`blender -b --python build.py -- /tmp/scans [id]`).
   - Every separate plant of a scan becomes its own piece `<id>_a`, `<id>_b`, …, origin where the stem leaves the ground, `-Z` front, metres, natural size.
   - Three levels `<piece>_0`, `_1`, `_2`: about 4 000, 1 000 and 200 triangles for a shrub, less for small plants. Thin out whole leaves and scale the rest up a little, so the plant keeps its fullness. Never collapse a leaf into a sliver.
   - Vertex colours, read by `game/world/shaders/plant.gdshaderinc` and `leaf.gdshader`: R sway (0 at the root, 1 at the tip of a bough), G flutter (0 on wood, 1 at leaf tips), B light that reaches this point (1 outside, about 0.35 deep inside, from ray casts), A one random value for each leaf.
   - Normals of leaves bent towards the outline of the whole plant (about half), so a bush is lit as one soft form.
2. Pictures packed into two atlases, `undergrowth_colour.webp` (with alpha) and `undergrowth_normal.webp` (normal in RG, roughness in B, translucency in A), at most 4096 × 4096. Leaf colour runs 12 pixels past the edge under the transparent part, or mipmaps show white rims. UVs of all pieces point into the atlas.
3. `patches.json`: twelve plant communities as recipes, `{"stream_bank": {"radius": 3.5, "pieces": [["fern_02_a", 6, [0.7, 1.3], "edge"], …]}}`: piece, count, scale range, where (`edge`, `middle`, `anywhere`). For stream bank, sal forest floor, deep jungle, banyan roots, dry slope, fallen trunk, shrine, bear grove, trail edge, meadow rim, cliff foot, cliff ledge.
4. `undergrowth.json`: for each piece height, radius, triangles for each level.

All of `game/models/nature/undergrowth/` stays under 60 MB.

## Looking at it

`look.py` renders every piece and every patch with Cycles on the CPU (960 × 540, 48 samples, denoised, low sun from behind the leaves, a 2.1 m figure for scale) from 1.5 m, 6 m and 25 m, for all three levels. Open the pictures and judge them against [quality](../quality.md). Paper cards, white rims, floating leaves, bald lower levels go back to work. A second thread judges the pictures of the first without having built them.

## Tests

`check.py`: triangle limits, names, origin, vertex colours within range and not constant, UVs inside the atlas, bleed under the alpha edge, every patch names existing pieces, total size.
