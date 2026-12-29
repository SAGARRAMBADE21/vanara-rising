# vr-air

The air: mist in the valleys, shafts of light, wind with gusts, drifting leaves, pollen, dust, embers, spray and blown snow. Space `aircliff`, Codex. In the games we measure ourselves against, the air between the camera and the mountain is what gives depth. Files: `game/effects/air/`, `game/data/air.json`, `game/tests/test_air*.gd`, `docs/air.md`.

Read `game/world/moods.gd` (light, fog and weather of each mood), `mist.gd`, `weather.gd`, `shaders/plant.gdshaderinc` (the wind that plants follow) and `game/world/terrain/world.json` (places, rivers, lakes, falls). Those files belong to this computer.

## What to make

`Air` (`res://effects/air/air.gd`, `Node3D`): `build(world: Node3D)`, then it works by itself.

1. **Mist where mist lies.** `FogVolume` nodes with an own fog shader: noise in two sizes drifting with the wind, dense at the bottom, ragged at the top. `air.json` says where: river gorges, the lake at dawn, valley floors, the foot of every waterfall, the bear grove, the cave floor. Heights come from `terrain.height_at`. Density follows the mood (`Moods.values.mist`) and is highest at dawn. Only the volumes within 220 m are visible, at most 12.
2. **Things that drift**, `GPUParticles3D` around the active camera (`get_viewport().get_camera_3d()`, so that it also works in cinematics), each switched by mood, by height over the ground and by what is near: falling leaves under trees, pollen and seeds in sunlight, midges over water, dust in the cave beams and on the cliffs, spray near falls, embers and ash at camps, snow blown from ridges. Leaves are small meshes that tumble, not flat quads that face the camera. They settle on the ground or fade out. Few and well made: at most 900 particles alive in all.
3. **Gusts.** `wind.gdshaderinc` with `vec3 wind_at(vec3 world, float time)`: a slow main direction, gust fronts that travel over the land, small whirls. `wind.gd` gives the same values to scripts (cloth, hair, birds, sound). Keep the result close to `plant_wind`, so grass, trees, leaves, fog and cloth move together. Sound listens to `gust(strength)`.
4. **Light shafts in the forest**: soft shafts below the crowns where the sun stands behind them, made in the fog, not as glowing sheets. No shafts at night or in rain.
5. `reduced_motion` halves the drift and stops the whirl, `quality` `low` drops the fog volumes and three quarters of the particles.

Limits on the RTX 5050 at 1600 × 900: 1.5 ms for all of it on `high`, 0.2 ms of script a frame. Nothing is created or freed while playing: pools only.

## Tests

Fog volumes stand on the ground and never inside a hill, the same seed gives the same places, `wind_at` in the script and in the shader's formula agree, every mood and every quality runs 600 frames without an error, the pool never grows, nothing is left after `clear()`. No Space can judge the look, so write `game/tests/show_air.gd`: it flies past ten places in the right mood and stops 3 s at each. This computer runs it, takes pictures and answers in `review/tasks.md`.
