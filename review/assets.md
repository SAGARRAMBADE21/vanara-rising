# Asset sources

The game's own assets are made by the scripts in `art-source/`. Since 30 December 2026 the ground, rock, plants and figures also build on free scans, bodies and animations, all under CC0 (free for any use, no credit needed) and listed below. Nothing was taken from the trailer.
A piece is "accepted" only after it was seen in the running game from near, middle and far ([docs/quality.md](../docs/quality.md)).

| Asset | Made with | Script | State |
| --- | --- | --- | --- |
| Land, rivers, trails | numpy: noise, water erosion | `art-source/world/make_terrain.py` | accepted |
| Distant mountains, 14 km around | numpy: rivers cutting into rising land | `art-source/world/rivers.py`, `make_vista.py` | in use, to be judged by the owner |
| Ground and rock surfaces | fifteen scans from Poly Haven, graded and packed | `art-source/scans/fetch.py`, `pack_ground.py` | accepted |
| Bark | miniature scenes modelled and photographed in Blender | `art-source/blender/surfaces.py`, `pack_surfaces.py` | to be replaced by scans |
| Rock faces | a volume broken along beds and joints, meshed with OpenVDB in Blender | `art-source/blender/cliffs.py` | accepted (second version; the first looked like clay) |
| Trees, bushes, ferns, vines, lotuses, boulders | grown in Blender, two levels of detail and far pictures | `art-source/blender/plants.py`, `pack_cards.py` | in use, leaves near by still to be improved |
| Leaf pictures | drawn in numpy | `art-source/textures/make_leaves.py` | to be improved |
| Water, waterfalls, mist | shaders and strands built in the game | `game/world/water.gd`, `game/world/shaders/` | accepted |
| Grass | blades grown in the shader | `game/world/grass.gd` | accepted |
| Sky, clouds, weather | shaders | `game/world/moods.gd`, `weather.gd` | accepted |
| Skin, fur, cloth, metal, carved stone surfaces | numpy | `art-source/textures/` | to be judged on the figures |
| Font files | see `review/status.md` | | |

Tools: Godot 4.8 (MIT), Blender 5.3.1 (GPL, its output belongs to the maker), Python with numpy, scipy and Pillow.

## Scans, bodies and animations from others

### Ground and rock: Poly Haven, CC0

| Id | Name | By | Page |
| --- | --- | --- | --- |
| `forrest_ground_01` | Forest Ground 01 | Rob Tuytel | https://polyhaven.com/a/forrest_ground_01 |
| `forest_leaves_02` | Forest Leaves 02 | Rob Tuytel | https://polyhaven.com/a/forest_leaves_02 |
| `forest_leaves_04` | Forest Leaves 04 | Rob Tuytel | https://polyhaven.com/a/forest_leaves_04 |
| `dry_decay_leaves` | Dry Decay Leaves | Amal Kumar | https://polyhaven.com/a/dry_decay_leaves |
| `brown_mud_leaves_01` | Brown Mud Leaves 01 | Rob Tuytel | https://polyhaven.com/a/brown_mud_leaves_01 |
| `forest_ground_04` | Forest Ground 04 | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/forest_ground_04 |
| `rocky_trail_02` | Rocky Trail 02 | Amal Kumar | https://polyhaven.com/a/rocky_trail_02 |
| `ganges_river_pebbles` | Ganges River Pebbles | Amal Kumar | https://polyhaven.com/a/ganges_river_pebbles |
| `river_small_rocks` | River Small Rocks | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/river_small_rocks |
| `coast_sand_01` | Coast Sand 01 | Rob Tuytel | https://polyhaven.com/a/coast_sand_01 |
| `snow_02` | Snow 02 | Rob Tuytel | https://polyhaven.com/a/snow_02 |
| `rock_face_03` | Rock Face 03 | Dario Barresi, Rico Cilliers | https://polyhaven.com/a/rock_face_03 |
| `cliff_side` | Cliff Side | James Ray Cock, Jenelle van Heerden, Dario Barresi | https://polyhaven.com/a/cliff_side |
| `aerial_rocks_02` | Aerial Rocks 02 | Rob Tuytel | https://polyhaven.com/a/aerial_rocks_02 |
| `monastery_stone_floor` | Monastery Stone Floor | Amal Kumar | https://polyhaven.com/a/monastery_stone_floor |

Scans that are fetched but not in the game yet stand in `art-source/scans/fetch.py`. They are added here when they are used.
