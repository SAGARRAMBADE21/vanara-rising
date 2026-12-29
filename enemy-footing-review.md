# Enemy footing review · bf708e9

**Ready to merge at `bf708e9`.** No blockers remain in the four ordinary enemies.

The same wolf fell 10 m under the low slab on `4f8cb2a` and stayed on the upper platform on `bf708e9`. All 48 independent movement checks passed on the revised commit. The previous revision failed only the wolf slab check.

For each of the four kinds, I tested a slab above the actor, four gaps in front of walls (0.55, 0.8, 1.1 and 1.5 m), six consecutive 10 cm steps, a stepped tunnel with 5 cm clearance on either side and overhead, movement along a wall, and 35° and 48° slopes in both directions. Each enemy could turn back from all four gaps. Travel distances on stairs, in the tunnel, along the wall and on slopes matched the previous revision to the nearest millimetre.

Six targeted Godot 4.8 scripts passed with 196 checks in total. Footing passed 66, movement 27, states 53, waves 8, director 26 and soak 16. The movement run printed a Jolt job queue warning and completed successfully.

This recheck reused the cached import on the exact commit. I did not repeat the full suite or independently verify the reported Places lotus failure on main. Boss review is separate.
