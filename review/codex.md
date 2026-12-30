# Stop: this Godot version is paused

The owner decided on 30 December 2026 to start the game new in Unreal Engine 5.9. Codex: finish the merge you are in, run the tests, push, and stop. Do not begin another task from this list. The new game lives in the branch `unreal` of this repo and shares nothing with this one. Nothing here is deleted.

---

# Work list for Codex

Written on 30 December 2026 for Codex on the owner's computer (Windows 11, RTX 5050 Laptop with 8 GB of video memory, 16 GB of RAM). Claude Code has stopped because its usage limit is close. The XO Cowork Spaces are out of use for now, so all work happens on this computer and in this repo.

## How to work

- Use your own copy of the files: `git worktree add ../vanara-codex -b codex-<task> origin/main`. The folder `../vanara-plants` holds the branch `plants` and becomes yours with task 3.
- One task, one branch. When it is checked: rebase on `origin/main`, run all tests, merge into `main`, push, and set the state in the table.
- Run only one heavy program at a time (Godot, Blender or a sculpting tool). Two together fill the memory.
- Make sure Godot and Blender use the NVIDIA card, not the Intel graphics. Godot prints the card's name when it starts.
- Keep at least 20 GB of disk free.

| What | Where or how |
| --- | --- |
| Godot 4.8 | `../tools/godot/Godot_v4.8-stable_win64_console.exe`, called `godot` below |
| Blender 5.3.1 | `../tools/blender/blender-5.3.1-windows-x64/blender.exe` |
| Import after a fresh copy | `godot --headless --path game --import` |
| All tests | `python tools/run_tests.py --godot <godot>` |
| Pictures of the world | `godot --path game --script ../tools/shots.gd --windowed --resolution 1600x900 --disable-vsync -- <folder> <name:mood:x,+height,z:tx,ty,tz> ...` |
| Pictures of a figure | `tools/figures.gd` in the branch `wip-figures` |

Viewpoints for comparing pictures: `lake:dawn:-470,+3,-262:-590,85,-430`, `trail:forest:-262,+3,-268:-240,+2,-235`, `kish:golden:60,+3,-190:168,+20,-178`, `red:cliffs:400,+3,90:520,+30,30`, `snow:snow:190,+3,-690:100,260,-1500`, `shore:muster:236,+4,700:-900,40,900`, `high:forest:-100,330,300:100,150,-900`.

## Tasks, in this order

| No. | Task | Branch to start from | State |
| --- | --- | --- | --- |
| 1 | Bring the finished parts into `main` | see below | in progress, Codex on this computer (`codex-integration`) |
| 2 | New land from real measured heights, shaped in Unreal | `land-unreal` | **taken by Claude Code. Codex: skip this one** |
| 3 | Trees, plants and grass from scans | `plants` | open |
| 4 | Main scene: chapter 1 playable from start to end | `main` | open |
| 5 | Chapters 2 to 7 in the main scene | `main` | open |
| 6 | Hanuman and the other figures | `wip-figures` | open |
| 7 | Windows build, full play-through, README | `main` | open |

### 1. Bring the finished parts into main

These branches were saved when work stopped. Nobody has reviewed the ones marked with a star. Read each one, mend it, test it, and merge it alone.

| Branch | Holds | Review |
| --- | --- | --- |
| `wip-vr-enemies` | the bosses, with the reviewers' probes and notes | merged, 56/56. The saved review notes and exploratory probes remain on the source branch. The Watcher still needs the cave floor in task 5 |
| `wip-vr-allies-14f774`* | allies who follow and fight | pending |
| `wip-vr-allies-cdd80e`* | crowds, animals, flocks | pending |
| `wip-vr-flight-9f77e2`* | flight controller, camera, course | pending |
| `wip-vr-flight-f010e7`* | storm clouds, Surasa, Simhika, Mainaka. Shares files with the branch above, so merge that one first | pending |
| `wip-vr-cinematics-c592af`* | films for wings, leap, remembering and ending | pending |
| `wip-vr-buildings-5bf95a`* | modelling kit, mace and ruined pillar. Judge the two models by `docs/quality.md` before merging them | pending |
| `wip-vr-undergrowth` | undergrowth pieces and plant communities from scans. Open: checks in the game and the last look at the pictures | pending |
| `vr-rocks-stones`, `vr-rocks-cliffs` | stones and cliff walls from scans. Open: collision within 8 cm on the large walls, the last renders, asset checks | pending |

The air effects (`wip-vr-air`) and climbing routes (`wip-vr-climb`) are finished as far as they go but exist only in the Space `aircliff`: its GitHub sign-in expired. Do not write them again; leave them until they are pushed.

Done when all of these are in `main` or listed here with the reason why not, and all tests pass.

### 2. New land from real measured heights

The owner was not satisfied with the land in Godot and decided to shape it with Unreal Engine 5.8, starting from the measured heights of Yosemite Valley (USGS, public domain). Godot stays the game's engine. Claude Code does this in the branch `land-unreal`, so leave these alone: `art-source/world/`, `game/world/terrain*`, `game/world/vista*`. Places and trails keep their positions as far as the new land allows; their heights change.

### 3. Trees, plants and grass from scans

Almost finished. Near plants and stones are drawn in whole squares, which costs up to 13 million triangles in the heaviest view. Draw them in smaller pieces around the camera. Known faults: bare slopes, pines like cones, flat strip-like broken trunks near (-470, 190) and (-440, 140), a green patch at the foot of the snow cliff.

Done when the forest floor looks dense, no view needs more than about 6 million triangles, and a frame takes at most 16 ms at 1600x900 on "high".

### 4 and 5. The main scene

`game/main.tscn` has to join everything. All wishes of the other parts are under "Requests" in [tasks.md](tasks.md); read them all first. The most important:

- Call `new_game()` or `load_slot()` before building the world, and free the old `saved` nodes, the player included.
- Order: `World`, `Places.build(world)`, player, `EncounterSpawner`, one `Cinematics.new()` beside the world, HUD, then `Quests.announce()`.
- The film `opening` plays before `Quests.start()`, and `ending` after `game_completed`. Call `Cinematics.abort()` and `load_slot()` in the same tick.
- Chapter 1 needs a walkable giant branch across the Pampa gorge, from about (-393, 81, -311) to (-337, 82, -325). Without it the game stops there.
- The player becomes Sugriva for `vali_duel`. The flight starts at the step `flight`.
- The fall limit `y = -120` must not hold inside the cave, whose floor is near -300.
- Connect the menus: new journey, continue, back to checkpoint, title, end of the credits.

Done when each chapter can be played from its first to its last step without errors, by hand and not only by a test.

### 6. Hanuman and the other figures

The owner rejected the first Hanuman (it is in `wip-figures`; do not use the model). The coat was too thick, the face flat and too human, the hair like strips of plastic, the eyes black, and the tail was missing. The owner wants open-source sculpting tools used, not shapes pushed by hand.

What he must look like, in our own design:

- Body: 2.1 m, shoulders about four heads wide, neck hidden by the trapezius, head low and forward, very large forearms and hands. Muscles visible under short, fine fur of 4 to 6 mm.
- Face: a bulging bare muzzle that includes the jaw, a snub nose, close-set deep golden eyes, a heavy brow, golden fur on the forehead, a white U-shaped tilaka with a red mark. Golden-bronze skin and monkey features. It must not resemble a real actor.
- Hair: thousands of fine wavy strands to the waist.
- Tail: about 7 cm thick, longer than the legs, an S-curve, a dark tip, with bones so that it moves.
- Clothes: dark dhoti, rudraksha beads, gold armlets, bracers and round earrings. He is always clothed, also in test pictures.

Planned way: concept pictures from our own written description, then a sculpt from them, then the shape carried over to the rigged MakeHuman body, then fur, hair, tail, clothes and the Quaternius animations. Names of bones and animations are in `docs/contracts.md`.

The owner approved these downloads into `../tools` (outside the repo): trellis.cpp 0.8.1 with the TRELLIS.2 q8 model, and stable-diffusion.cpp with Z-Image-Turbo, its text reader and its VAE. About a third is there (6.9 of 20.5 GB); the owner stopped this download on 30 December. Do not start it again without asking. `python ../tools/get_models.py tools`, then `picture`, then `sculpt` continues them and checks every file; about 13.6 GB are missing. Unpack the programs into their own new, empty folders.

Show the owner Hanuman before building anyone else. After him: Sugriva, Vali, Angada, Jambavan, the Vanaras, Rama, Lakshmana, Tara, Sita, Swayamprabha, Sampati, the enemies and the animals.

### 7. Build and play-through

Encode the sound to Ogg (`art-source/audio/build.py`), export for Windows (the filter must include `*.json` and `*.txt`), play the whole game on the RTX 5050, and write frame rate and faults into `review/test-report.md`. Bring README, `review/` and `docs/credits.md` up to date.
