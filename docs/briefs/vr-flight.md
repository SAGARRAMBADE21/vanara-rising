# vr-flight

The last part of the game: Hanuman flies over the ocean. Files: `game/flight/`, `game/tests/test_flight*.gd`.

It must feel like joy after the storm: speed, height, wind, light. Two to three minutes. Not a shooting game.

- `flight.gd` (`Node3D`), contract in `docs/contracts.md`. The body follows a long spline from `(486, 420, 700)` to `z = 9000`, and the player moves freely 45 m to each side and 28 m up and down around it: move keys to steer, sprint to dive faster, `dodge` for a roll, `jump` for a burst through a cloud. Speed 55 to 95 m/s. Bank and pitch the model with the movement.
- Four parts: out of the storm (lightning, rain, dark towers of cloud, boulders thrown by the last rakshasas from below), into the light (cloud sea at sunrise, a flock of geese to fly with), the mountain that rises from the ocean to offer him rest (Mainaka: touch its peak with a tap and go on; it is a friend, not a danger), the vision (night, storm, the mountain of herbs on his palm, glowing plants), then the far shore with small lights.
- Rings of light and wind currents give speed. Hitting a cloud tower or a boulder shakes and slows, never kills. Nothing can be failed. It always arrives.
- `flight_camera.gd`: behind and a little below, wider at speed, not with `reduced_motion`.
- Everything visual through small nodes with a clear name and a stand-in: `CloudSea`, `CloudTower`, `Boulder`, `Ring`, `Geese`, `Mainaka`, `HerbMountain`, `FarShore`. This computer replaces the looks later, so keep looks and logic in separate scripts. Few draw calls: `MultiMeshInstance3D` for repeated things, pool the boulders.
- Moods with `Events.mood_requested`: `storm`, `clouds`, `storm`, `clouds`. Dialogue `ch7_visions` runs during the flight without stopping it, `ch7_end` comes after it.
- Pause, reduced motion and loss of focus work. The game can be saved before and after, not during.

Tests: arrives with no input, with full input to each corner and with random input, within 200 s at 30, 60 and 144 frames a second; never leaves the corridor; `flight_done` once; no node is left behind.
