# Forest floor

The plant library lives in `game/models/nature/undergrowth/`. The source is
the [CC0 Poly Haven scans](briefs/vr-undergrowth.md#source) listed in the brief.
World placement and approval in the light of each location happen separately.

## Loading the pieces

Look up a piece ID in `undergrowth.json`. Each entry gives its full-detail
height and horizontal radius in metres, and the triangle count at each level.
Load `<id>.glb` and select **one** mesh node, `<id>_0` for close views,
`<id>_1` for middle distance or `<id>_2` for the far silhouette. They share a
root at the soil surface. In Godot, Y points up and the front faces −Z.
Keep the same transform when switching levels.

Use the exported UVs with both atlases. Bind `undergrowth_colour.webp` as
sRGB to `leaves` in `leaf.gdshader`. Keep its alpha for the cutout, disable
repeat and retain mipmaps. `undergrowth_normal.webp` is linear data, with
tangent-space normal XY in RG, roughness in B and translucency in A. Keep all
four channels. The current game leaf shader uses the colour map and vertex
data. The Cycles preview also uses the packed normal map.

| Vertex channel | Meaning |
| --- | --- |
| Red | Bough sway, anchored at the foot |
| Green | Leaf flutter, still on wood |
| Blue | Exposure to the sky, lower inside the plant |
| Alpha | Variation per leaf, separate from cutout opacity |

## Communities

`patches.json` is keyed by habitat. Each `pieces` row holds the piece ID,
instance count, uniform scale range and band for the roots. The radius is
in metres. Leaves can reach beyond it. In the preview, middle covers the
inner 68% of the radius, edge runs from 65% to the rim, and anywhere spans
the whole disc. Draw squared distance uniformly between the squared limits
to keep density even per unit area. Vary yaw and scale independently.

The preview uses the habitat ID as the random seed and places large crowns
first. Small plants grow in colonies. In the world, vary the seed by patch,
project each stem to the terrain, and leave space around routes, interactions
and combat areas. These recipes supply the vegetation beside existing trees,
rocks, fallen trunks and shrines.

| ID | Radius (m) | Character |
| --- | ---: | --- |
| `stream_bank` | 3.5 | Broad leaves under pachira, arching ferns at the waterline |
| `sal_forest_floor` | 2.7 | Low spreading ferns, sorrel and scattered bark below shrubs |
| `deep_jungle` | 3 | Tall overlapping crowns, striped leaves and a nettle fringe |
| `banyan_roots` | 1.85 | Moss and fallen wood among broad leaves, sorrel at the roots |
| `dry_slope` | 2.6 | Thorny shrubs with dry grass, sticks and low weeds between them |
| `fallen_trunk` | 1.65 | Branches, bark strips and moss in the centre, ferns at the ends |
| `shrine` | 1.5 | A low border of periwinkle around calathea |
| `bear_grove` | 3.1 | Large spreading shrubs, nettles and snapped wood |
| `trail_edge` | 1.35 | A fern bank tapering into flattened grass |
| `meadow_rim` | 1.8 | Small flowering plants among seed heads and grass |
| `cliff_foot` | 2.3 | Shrubs over moss with successive tiers of ferns |
| `cliff_ledge` | 1.05 | Compact thorny growth with a low wind-exposed fringe |

## Rebuilding and inspecting

From the repository root in the Space, use the Blender launcher with its
bundled libraries. The build downloads the named sources into `/tmp/scans`.
Keep scans and previews outside the game.

```sh
src=art-source/scans/undergrowth
/tmp/blender/run.sh -b -t 2 --python-exit-code 1 --python "$src/build.py" -- /tmp/scans
flock /tmp/render.lock /tmp/blender/run.sh -b -t 2 --python-exit-code 1 --python "$src/look.py" -- build/undergrowth fern_02_b stream_bank
```

Omit IDs to render every piece and community. Use `--level 0`, `--level 1` or
`--level 2` to inspect one level. Use `--resume` with an unchanged
build to skip existing pictures. For a changed mesh, atlas or recipe, render
the affected IDs again without that flag. Keep the outer `flock` so queued
jobs wait before Blender loads. On a shared machine, run one ID per command
with `--resume` to share the studio backgrounds and let other jobs run
between IDs.

Compare `<id>/<level>_<distance>m.png` across levels 0, 1 and 2. Each picture
is 960 × 540, rendered with CPU Cycles, 48 samples with adaptive sampling,
denoising and a low backlight. At 1.5 m the camera frames the plant or the
near edge of a patch. The 2.1 m figure may be cropped at this distance.
At 6 m and 25 m the camera looks at the centre. Individual pieces share
the fixed studio background at those distances. Cycles retraces the plant
and its shadow at full pixel density for each view.

Look first at the contact with the ground, then at the edges against the
light. Check for floating leaves, rectangular outlines, white rims and
large changes in crown coverage between levels. Compare each patch at the
same distance to catch a whole layer disappearing at once.
