# Scanned rocks and cliffs

The library lives in `res://models/nature/rocks/`. The source meshes and maps are CC0 2K glTF scans from [Poly Haven](https://polyhaven.com/). The input list is in [build.py](../art-source/scans/rocks/build.py). The raw downloads stay in `/tmp/scans/`.

## Place a cliff

[cliffs.json](../game/models/nature/rocks/cliffs.json) stores one local layout per key. Put the root on the ground and turn the whole formation to face the player. The primary face looks toward −Z. The root is centred across X and Z, with Y = 0 at the terrain line. Several feet extend below this plane to hide the scan rims. Keep the relative heights when fitting a slope. Moving pieces independently can separate an overhang from its support.

Each part is `[id, [x, y, z], [yaw, pitch, roll], scale]`. Positions are metres in Godot axes. Angles are degrees in Godot's YXZ order. Apply uniform scale about the individual stone's foot, then rotate and translate. The same transform positions its collision mesh.

```gdscript
func part_transform(part: Array) -> Transform3D:
    var pos: Array = part[1]
    var angles: Array = part[2]
    var euler := Vector3(angles[1], angles[0], angles[2]) * (PI / 180.0)
    var basis := Basis.from_euler(euler, EULER_ORDER_YXZ)
    return Transform3D(basis.scaled(Vector3.ONE * float(part[3])), Vector3(pos[0], pos[1], pos[2]))
```

The `size` field gives full level 0 bounds in metres as width, height and depth, including buried stone. Use the following widths for initial spacing.

| Layout | Width | Placement |
| --- | ---: | --- |
| `cliff_wall_a` | 42.9 m | Long broken ridge with one high shoulder. Set the back into a hillside. |
| `cliff_overhang_a` | 26.4 m | High projecting lip. Leave open ground under the centre. |
| `cliff_overhang_b` | 30.5 m | Lower recess on the positive X side, with scree at its edges. |
| `cliff_arch` | 32.4 m | Run the path along Z near local X = 0. The opening spans about 5 m at ground level and admits a 4 m tall passage. |
| `cliff_shelf` | 29.5 m | Start near (−9, 0, −5) and traverse toward +X. The landings rise through about 1, 1.8, 3.2, 4 and 5.4 m. |
| `cliff_gorge_corner` | 33.7 m | The positive X end bends back toward the entrance. Leave room on the −Z side for the return. |
| `cliff_tower_a` | 22.3 m | High single summit with flared buttresses. |
| `cliff_tower_b` | 21.7 m | Lower divided skyline, with the taller tooth on the negative X side. |

The arch and shelf measurements refer to visible geometry. Check actual clearance against the installed collision and terrain before marking a traversal route. The backs close the scans. Keep the broad returns against terrain and reserve the scanned faces for player approaches.

## Load a stone

[rocks.json](../game/models/nature/rocks/rocks.json) lists each piece's size, triangle counts, hull count, map dimensions and use (`wall`, `boulder`, `scree` or `wood`). The stone pivot is at the horizontal centre of its bounds at the lowest point. A loose stone with a curved bottom usually needs a little burial.

- Select one mesh from `<id>.glb`. The names `<id>_0` through `<id>_3` run from most detailed to least detailed. All levels share the same material maps.
- Use `<id>_hull` only for static collision. Preserve concavities with a triangle mesh shape and bake scale into collision vertices. Keep collision independent of the visible level.
- Bind `<id>_colour.webp` as sRGB albedo. Read `<id>_normal.webp` as a tangent-space OpenGL normal, green up. Read `<id>_arm.webp` as linear data with occlusion in red, roughness in green and metallic in blue. Supply these maps separately when loading the GLB.

## Rebuild and inspect

Run from the repository root with Blender 5.3.1. Omit the final scan name to rebuild the whole set. A moss set can also be rebuilt by its individual piece ID.

```sh
/tmp/blender/run.sh -b --python-exit-code 1 --python art-source/scans/rocks/build.py -- /tmp/scans namaqualand_cliff_01
/tmp/blender/run.sh -b --python-exit-code 1 --python art-source/scans/rocks/check.py
flock /tmp/render.lock /tmp/blender/run.sh -b --python-exit-code 1 --python art-source/scans/rocks/look.py -- build/rocks cliff_arch
```

The renderer accepts any number of stone and cliff IDs after the output directory. Omit IDs for the entire library, or use `cliff_arch:12m` for just one frame. The suffixes are `near`, `12m` and `60m`. On a shared machine, run one frame per lock so other artists can work between frames.

The inspection scene uses the exported level 0 geometry and its three maps, a low sun, ambient fill modulated by the occlusion map and a 2.1 m ochre figure. The 960 × 540 PNGs use CPU Cycles with 48 samples, adaptive sampling and denoising. Distances are measured along the horizontal view direction from the frontmost point. The near framing adapts to the piece, with the figure farther back for small debris. The long lens on single pieces shows the reverse side. The long shot of an assembly shows its full silhouette. Confirm material response and detail transitions separately under the game's lighting.
