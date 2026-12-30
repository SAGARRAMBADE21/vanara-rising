# Instructions for coding agents

**This Godot version is paused since 30 December 2026.** The owner starts the game new in Unreal Engine, in the branch `unreal`. Do not start new work here.

Vanara Rising is a 3D open-world game in Godot 4.8 about Hanuman and the rise of the Vanara army. You are most likely here to continue the work.

1. Read [review/codex.md](review/codex.md): the open tasks in order, the commands, and what not to do.
2. Read [docs/contracts.md](docs/contracts.md) (who promises what to whom) and [docs/quality.md](docs/quality.md) (what may go into the game).
3. Take the first open task, mark it in `review/codex.md` as yours, and push that change before you start.

Rules that always hold:

- **No slop assets.** The owner has rejected work that looked generated. Look at every model and texture in the running game, from near, middle and far, before you call it done.
- **Ask the owner before any download or install.** Give the name, source, size and reason, and wait for the answer. Exceptions already approved are listed in `review/codex.md`.
- Never commit keys, tokens, passwords, or files over 50 MB.
- Do not copy footage, pictures, music or faces from the trailer. Everything is original or under a free licence, listed in `review/assets.md` and `docs/credits.md`.
- Treat the figures of the Ramayana with respect: Hanuman kneels when his health runs out, he never dies.
- Commit and push after every finished piece. Before a merge into `main` the whole test suite passes.
- Report honestly. Write what failed and what was not tested.
