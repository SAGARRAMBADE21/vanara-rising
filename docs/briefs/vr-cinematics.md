# vr-cinematics

The great moments of the trailer, played by the game's own characters. Files: `game/cinematics/`, `game/data/cinematics/`, `game/tests/test_cinematic*.gd`.

Read `review/scenes.md` (what each moment looks like in the trailer) and `review/story.md`. Our own staging and our own words, nothing copied.

- `cinematics.gd`: contract in `docs/contracts.md`. Data, one JSON file each: `actors` (id, model, start place, yaw), `shots` (seconds, camera `from`/`to` positions and look-at points, field of view, ease, handheld sway), `cues` (time, actor, `act`/`hold`/`move`/`turn`/`look`), `events` (time, `sfx`, `music`, `mood`, `shake`, `slow` time scale, `effect` id, `dialogue` id, `fade`). Positions are relative to a named place of the world (`terrain.place(id)`) with a yaw, and heights follow the ground.
- Skip: hold `interact` or `pause` for 0.8 s. A skip still applies the end state and emits the same events once. `reduced_motion` turns off sway, `reduced_flash` softens flashes. Bars above and below through `res://cinematics/bars.gd`.
- A cinematic never leaves the camera, the time scale, the player's control or an actor behind, also when the game is paused, reloaded or closed in the middle.
- The list:
  - `opening` (40 s): dawn over the lake and the falls, egrets, a hand holding water to the sun, Hanuman in prayer, the title.
  - `rama_test` (35 s): Rama draws the bow beside the huge bones of the buffalo demon. One arrow goes through seven sal trees and comes back. Sugriva kneels, Hanuman smiles. The trees are props `sal_trunk`, the arrow is an effect `rama_arrow`.
  - `vow` (15 s): the fire between Rama and Sugriva, hands joined.
  - `vali_arrow` (30 s): the brothers in the rain, the golden necklace, an arrow of light from the dark. Vali sinks to his knees. No blood. Tara comes. Quiet.
  - `army_rally` (45 s): conches, drums, vanaras from four quarters stream onto the plain (`Crowd`), bears, Sugriva on the rock, the roar.
  - `cave_out` (12 s): closed eyes, white light, the sound of the sea.
  - `vision_ashoka` (40 s): blue mist, Sita beneath the tree, the guards, the blade of grass, unafraid.
  - `wings` (25 s): Sampati's burnt wings grow back in gold light, he flies off over the sea.
  - `remember` (30 s): Jambavan speaks, Hanuman grows, wind, lightning behind him.
  - `leap` (20 s): the stone cracks beneath his feet, trees bend, the sea draws back, he is gone.
  - `ending` (45 s): the far shore, the ring, the names of the makers can run over it.
- Rama, Lakshmana, Sita, Hanuman and all others are shown with respect: calm faces, no comedy, no gore.

Tests: every file is valid (actors, animations, places, sounds and dialogue ids exist), plays to the end at 30, 60 and 144 frames a second, skips at every shot, always restores camera, time scale and control, and emits its event exactly once.
