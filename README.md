# Vanara Rising, in Unreal Engine 5.9

A new start of the game about Hanuman and the rise of the Vanara army, from the Kishkindha Kand. It takes nothing from the earlier Godot version, which stays in the branch `main`.

First goal: **one real-looking valley that you can walk through.** Nothing else is built before that looks right.

- [review/plan.md](review/plan.md): what is built, in which order, and what is done
- `land/`: the scripts that turn measured heights into the land
- `plants/`: the script that decides where every tree stands
- `ground/`: the scripts that fetch the scanned surfaces and work out where each one lies

## Open it

1. Install Unreal Engine 5.9, and Python with `numpy`, `scipy` and `pillow`.
2. Run `python land/water.py`, then `python land/fall.py`. They cut the river and lake beds into the measured land and compute the waterfall. Then `python ground/fetch.py` (491 MB from Poly Haven, saved beside this folder in `sources/polyhaven`), `python ground/pack.py`, `python ground/cover.py` and `python plants/place.py`. `python land/far.py <yosemite_2m.npy>` builds the mountains around the valley; `land/measured.py` makes that file from the four measured maps.
3. Run `sh unreal/start.sh` (Git Bash). It opens the editor. The first time it says that the map is missing.
4. Run `python unreal/call.py` with each of these in turn: `unreal/shape.py` (land), `unreal/sky.py` (sun, air, clouds), `unreal/water.py` (river, lake, stream), `unreal/fall.py` (waterfall and rapids), `unreal/surfaces.py` (scans), `unreal/grass.py` (grass and low plants), `unreal/ground.py` (the land's material), `unreal/trees.py` (trees, bamboo, bananas, ferns) and `unreal/far.py` (the mountains around).
5. `python unreal/photo.py pictures` takes the pictures from the fixed places. Run `unreal/calm.py` before and after it: it switches off, and on again, the slowdown of an editor window in the background.
6. If something was moved by a wrong click, `unreal/home.py` puts it back.

The scripts reach the editor over `localhost:8000`, which other computers cannot open.

## What is not in this repo

The level files, because the scripts above build them.


Epic's plants, rocks and materials may be used in the game but not handed on as files, so they are not on GitHub. `review/assets.md` lists each one with its page. Add them to the project with the Fab window in Unreal before running `unreal/grass.py`.
