# Asset sources

Every asset is original and made for this game by the scripts in `art-source/`. Nothing was downloaded or taken from the trailer.
A piece is "accepted" only after it was seen in the running game from near, middle and far ([docs/quality.md](../docs/quality.md)).

| Asset | Made with | Script | State |
| --- | --- | --- | --- |
| Land, rivers, trails | numpy: noise, water erosion | `art-source/world/make_terrain.py` | accepted |
| Ground, bark and rock surfaces | miniature scenes modelled and photographed in Blender, finished in numpy | `art-source/blender/surfaces.py`, `pack_surfaces.py` | accepted |
| Rock faces | a volume broken along beds and joints, meshed with OpenVDB in Blender | `art-source/blender/cliffs.py` | accepted (second version; the first looked like clay) |
| Trees, bushes, ferns, vines, lotuses, boulders | grown in Blender, two levels of detail and far pictures | `art-source/blender/plants.py`, `pack_cards.py` | in use, leaves near by still to be improved |
| Leaf pictures | drawn in numpy | `art-source/textures/make_leaves.py` | to be improved |
| Water, waterfalls, mist | shaders and strands built in the game | `game/world/water.gd`, `game/world/shaders/` | accepted |
| Grass | blades grown in the shader | `game/world/grass.gd` | accepted |
| Sky, clouds, weather | shaders | `game/world/moods.gd`, `weather.gd` | accepted |
| Skin, fur, cloth, metal, carved stone surfaces | numpy | `art-source/textures/` | to be judged on the figures |
| Font files | see `review/status.md` | | |

Tools: Godot 4.8 (MIT), Blender 5.3.1 (GPL, its output belongs to the maker), Python with numpy, scipy and Pillow.
