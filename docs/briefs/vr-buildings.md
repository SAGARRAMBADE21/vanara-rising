# vr-buildings

Architecture, ruins, props and weapons, made by scripts. Files: `art-source/props/`, `game/models/props/`, `docs/props.md`.

**Python's standard library only.** No Blender, no numpy, no install and no Godot needed. This computer loads your models in the game, looks at them and writes back what should change.

- `art-source/props/mesh.py`: a small kit. Lathe, extrude along a path, bevelled box, arch, tube, loft, mirror, array, noise for worn stone, chips at edges, smooth and hard normals by angle, UVs in metres (1 UV = 2 m), vertex colour (red 0, green 0, blue = shade in corners from 0 to 1, alpha = own tint). Writes binary glTF 2.0 (`.glb`), one primitive per material, material names from `docs/contracts.md`. With a checker: valid file, no holes where a body must be closed, no faces turned inside, normals of length 1, size and triangle count as listed. Write and check this first, push it, then split the models over several threads, each with its own file.
- `python3 art-source/props/build.py [names]` writes them all, the same bytes each time. `docs/props.md`: a table with id, what it is, size, triangles, collision (`box`, `boxes`, `mesh`, `none`) and the place where it stands. Put simple collision boxes in a second mesh named `<id>-colonly`.
- Style: ancient, carved from the hill, South Indian granite of an imagined age: heavy, rounded, worn, with moss in the corners. Lotus bands, rows of petals, friezes of running vanaras as simple relief, elephants at the foot of stairs. No crosses, no European castles, no modern shapes. The shrine is a place of worship: plain, correct and dignified.
- Triangles: hero pieces up to 25 000, large repeated pieces up to 6 000, small props up to 2 500. Give anything over 4 000 a second mesh `<id>_far` with a quarter of the triangles.
- First list, by need:
  1. `gada` (Hanuman's mace, 1.5 m, gold with a ribbed head), `bow_rama`, `quiver`, `arrow`, `club_sugriva`, `axe_raider`, `trident`, `horn_blade`, `necklace_vali`, `crown_hanuman`, `crown_sugriva`, `ring_rama`.
  2. `offering_vessel`, `conch`, `lamp_stand`, `lamp_floor`, `lamp_hanging`, `vow_fire` (stones and wood), `drum`, `banner`, `garland`, `basket_fruit`, `clay_pots`, `rope_bridge_post`.
  3. `shrine_linga` with its base and a stone Nandi, `shrine_steps`, `ruin_pillar_a/b/c`, `ruin_wall_a/b`, `ruin_arch`, `courtyard_floor` (18 m, broken paving), `stone_face` (weathered, 6 m).
  4. `kishkindha_gate` (14 m high, between two cliffs), `rock_house_a/b/c` (cave dwellings with balconies and lit windows, material `glow`), `terrace_edge`, `stairs_wide`, `pavilion`, `throne`, `throne_canopy`, `duel_ring_stone`, `bridge_stone`, `water_stair`.
  5. `sal_trunk` (straight, 1.4 m thick, 16 m, with a hole the arrow makes as `sal_trunk_hit`), `dundubhi_bones` (skull and ribs of a giant buffalo, 9 m), `giant_branch` (a living branch as wide as a road over a 50 m gorge, walkable top, roots, vines), `stone_map` (the four quarters cut into a slab, 5 m), `leap_stone` and `leap_stone_cracked`.
  6. Cave: `cave_column_a/b`, `stalactites`, `crystal_group` (`glow`), `golden_tree`, `cave_gate`, `ascetic_seat`. Ashoka garden: `ashoka_tree_trunk`, `garden_wall`, `garden_pillar`, `spear_rack`.

After each group: check, build, commit, push. Then go on with the next group.
