# Vanara Rising, in Unreal Engine 5.9

A new start of the game about Hanuman and the rise of the Vanara army, from the Kishkindha Kand. It takes nothing from the earlier Godot version, which stays in the branch `main`.

First goal: **one real-looking valley that you can walk through.** Nothing else is built before that looks right.

- [review/plan.md](review/plan.md): what is built, in which order, and what is done
- `land/`: the scripts that turn measured heights into the land

## Open it

1. Install Unreal Engine 5.9 and Python with `pillow`.
2. Open `VanaraRising.uproject`. The first time it says that the map is missing.
3. With the editor open, run `python unreal/call.py unreal/shape.py`, then `python unreal/call.py unreal/sky.py`. This builds the level in under a minute. After every later start, `python unreal/call.py unreal/load.py` shows the whole valley.
4. `python unreal/photo.py pictures` takes the pictures from the fixed places.

The scripts reach the editor over `localhost:8000`, which other computers cannot open.

## What is not in this repo

The level files, because the two scripts above build them.


Epic's plants, rocks and materials may be used in the game but not handed on as files, so they are not on GitHub. `review/assets.md` will list each one with its page, so that anyone can add it to their own copy.
