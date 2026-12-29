# Props

Written by `python3 art-source/props/build.py` from the model files in `art-source/props/models/`. Don't edit it by hand: after a merge, build again.

- `game/models/props/<id>.glb`, metres, `+Y` up, `-Z` the front, 1 UV = 2 m. Meshes `<id>`, `<id>_far` (a quarter of the triangles, for pieces over 4 000) and `<id>-colonly` (collision boxes).
- Vertex colour: red and green 0. Blue is the shade in the corners, 0 in the open and 1 deep in a groove: put moss, soot and dirt there and darken the light from the sky with it. Alpha is the tint of that one stone or part, 0.5 is neutral.
- Forms, chips and worn edges are modelled. Grain and stains are left to the shaders.
- Collision: `box` and `boxes` are in the file, `mesh` means use the visible mesh, `none` means the piece does not block.

| Id | What it is | Size x × y × z (m) | Triangles (far) | Collision | Origin | Where it stands |
| --- | --- | --- | --- | --- | --- | --- |
<!-- table -->

## What changed after looking

<!-- notes -->
