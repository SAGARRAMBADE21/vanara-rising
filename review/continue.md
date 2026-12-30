# How to continue

Everything needed is in this repo. If a Space breaks, start from here on any other machine.

1. Clone the repo and read [docs/contracts.md](../docs/contracts.md) and [docs/outline.md](../docs/outline.md).
2. Look in [codex.md](codex.md) for the open work in order, in [tasks.md](tasks.md) for the wishes between the parts, and in [status.md](status.md) for what works.
3. Get Godot 4.8 stable. On a machine without a screen: `Godot_v4.8-stable_linux.x86_64.zip` from the Godot releases on GitHub.
4. Import once: `godot --headless --path game --import`.
5. Run the tests: `python3 tools/run_tests.py --godot <path to godot>`.
6. Models and textures are made by the scripts in `art-source/`. They need Blender 5.3 and Python with numpy, scipy and Pillow. The finished files are already in `game/`, so this is only needed to change them.
