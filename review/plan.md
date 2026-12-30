# Plan

Started on 30 December 2026. Rules: no slop assets, nothing from the trailer is copied, no download without the owner's OK, no keys or passwords in the repo.

## The valley

About 4 by 4 km, one height point per metre, from the measured heights of Yosemite Valley (US Geological Survey, public domain). The map is mirrored and reshaped, so it becomes our own place and not a copy of a park.

| Zone, from low to high | Ground | Plants |
| --- | --- | --- |
| River and lake shore | wet sand, round stones | reeds, low bushes, lotus in still water |
| Riverside forest | dark earth, roots, leaves | tall broad trees, ferns, vines |
| Meadow | grass, flowers | single large trees |
| Slope forest | needles, moss, fallen trunks | dense dark trees, ferns |
| Foot of the cliffs | boulders, gravel | bushes, small trees between the rocks |
| Cliffs | bare rock, wet streaks at the waterfalls | grass on ledges |
| Heights | rock and snow | none |

Light: low warm sun from the side, mist over the water.

![Shape only, no materials or plants yet](valley_shape.jpg)

Loading it into Unreal: Landscape mode, *Import from File*, `land/valley_4033.png`, section size 63 x 63 quads, 2 x 2 sections, 32 x 32 components, location Z 63398.7, scale 100 / 100 / 248.5272. The numbers are in `land/valley.json`. The valley floor then lies at height 0 and the highest rim at 1,270 m.

## Order

| Step | What | Done when | State |
| --- | --- | --- | --- |
| 1 | Shape | the land stands in Unreal and its outline looks right from the valley floor and from above | height map ready (`land/valley_4033.png`), waiting for the engine and the owner's yes to the shape |
| 2 | Water | river, lake and one large waterfall | open |
| 3 | Ground | rock, earth, grass and sand follow slope and height, with hard natural borders | open |
| 4 | Plants | the seven zones can be told apart, no bare places | open |
| 5 | Light | the owner likes the picture | open |
| 6 | Walk | a figure walks through the valley at 60 frames a second on the RTX 5050 | open |
| 7 | Hanuman, then the story | planned after step 6 | open |

The owner sees a picture after every step, before the next one begins.

## Who does what

Claude Code, on the owner's computer. Codex waits until there is work that can be split.
