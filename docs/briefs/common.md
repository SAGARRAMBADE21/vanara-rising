# For every project

Read first: [contracts](../contracts.md), the [quality gate](../quality.md), [outline](../outline.md), your own brief.

- Keep to your own files. Another project is changing the rest at this moment.
- Get Godot 4.8 for Linux only from the official release, `https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip` (63 MB, approved by the owner). Put it in `/tmp/godot48/`, outside the repo. Install nothing else.
- Only in the Space `cliffassets`: Blender 5.3.1 from `https://download.blender.org/release/Blender5.3/blender-5.3.1-linux-x64.tar.xz` (406 MB, approved by the owner) in `/tmp/blender/`, and the scans named in your brief in `/tmp/scans/`, shared by both projects. `/tmp` may be emptied: fetch again when something is missing. Two cores and 8 GB of memory: one render at a time in the whole Space (`flock /tmp/render.lock`).
- Every feature has a headless test in `game/tests/`. A test script must not name an autoload or a `class_name` that depends on one at compile time: `load()` such scripts inside `_initialize()` after `await process_frame`, and reach autoloads with `root.get_node("Events")`.
- Before you say something works, run `python3 tools/run_tests.py --godot /tmp/godot48/Godot_v4.8-stable_linux.x86_64` and give its last line.
- One thread writes, another on the other runtime reviews and tests (where the Space has both). The reviewer looks for wrong behaviour, not style, and the writer fixes what is found.
- When a piece is checked: merge it to `main` in the project, `git pull --rebase origin main`, run the tests again, push. Small pushes, often.
- Never commit keys, tokens, passwords, email addresses, `.xo/`, `.claude/` or `.codex/`. Commit as `SAGARRAMBADE21 <241298048+SAGARRAMBADE21@users.noreply.github.com>`.
- Do not open pull requests, issues or releases, deploy anything or change the settings of the Space.
- Lean code. No add-ons, no unused options, comments only where the reason is not obvious.
- Finish with a short report: what works, the tests that ran, what is not done.
