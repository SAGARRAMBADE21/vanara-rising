# vr-climb

Climbing the cliffs, as in Uncharted and Tomb Raider, but for a vanara: quick, sure and joyful. Space `aircliff`, Codex. Files: `game/world/climb/`, `game/data/climb.json`, `art-source/world/climb_routes.py`, `game/tests/test_climb*.gd`, `docs/climb.md`.

The movement itself is in the player (`game/actors/player/`, project `vr-player-combat`): he clings to any body on layer 7, moves over it with the move keys, jumps to push off and climbs over the top edge. Read it as soon as it is on `main`, and don't change it. Write what you need under "Requests" in `review/tasks.md`. You make the walls, the routes and what makes them exciting.

## What to make

1. `climb_routes.py` reads the height map (`game/world/terrain/`) and finds where a climb is possible and beautiful: slope above 55°, 12 to 70 m high, with a view. It writes proposals, and you choose. Wanted routes: the red cliffs from (420, 70) up to (560, 40), needed by the story; both walls of the Pampa gorge from the river at (-360, 51, -318), so a fall is never the end; behind the shrine falls at (-480, 30); the rock of Rishyamuka; the crags beside the gate of Kishkindha; the snow pass; the last wall of Mahendra under (486, 196, 604).
2. `climb.json`: every route as a chain of pieces with their positions, each point on the real ground: `wall` (free climbing), `ledge` (hang and shimmy), `rest` (a shelf to stand on, 1.2 m deep or more), `gap` (jump of at most 7 m), `vine` (climb and swing), `crumble` (gives way 1.2 s after the first touch, comes back after 8 s), `slab` (slides down, jump off in time).
3. `ClimbRoutes` (`res://world/climb/climb_routes.gd`, `Node3D`): `build(world: Node3D)`. Collision on layer 7, a little in front of the rock and following its shape. Signs that a hand has been here: pale worn holds, hanging roots, tufts of grass on ledges. Name the models you want in `docs/climb.md`, this computer and `vr-rocks` make them. Until then nothing is drawn, only the collision works.
4. Never a dead end: from every point of a route there is a way on or down, a fall is survivable or caught by water or a ledge, and a checkpoint is near the foot (ask `vr-places`).
5. A rhythm for each route in one line in `docs/climb.md`: what is easy, what is the surprise, where the view opens.

## Tests

A robot with the player's sizes (2.1 m, radius 0.45) climbs every route from the foot to the top and back without leaving it. No piece floats more than 0.25 m from the rock or lies inside it, no gap is wider than the jump, crumbling holds come back, the red cliffs work from both ends. When the player is on `main`, the same with the real player through input actions.
