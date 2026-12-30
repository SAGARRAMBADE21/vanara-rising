# Plan

Started on 30 December 2026. Rules: no slop assets, nothing from the trailer is copied, no download without the owner's OK, no keys or passwords in the repo.

## The valley

About 4 by 4 km, one height point per metre, from the measured heights of Yosemite Valley (US Geological Survey, public domain). The map is mirrored and reshaped, so it becomes our own place and not a copy of a park.

| Zone, from low to high | Ground | Plants |
| --- | --- | --- |
| River and lake shore | round river stones | reeds, low bushes, lotus in still water |
| Riverside forest | dark earth, roots, leaves | tall broad trees, ferns, vines |
| Meadow | grass, flowers | single large trees |
| Slope forest | needles, moss, fallen trunks | dense dark trees, ferns |
| Foot of the cliffs | boulders, gravel | bushes, small trees between the rocks |
| Cliffs | bare rock, wet streaks at the waterfalls | grass on ledges |
| Heights | rock and snow | none |

Light: low warm sun from the side, mist over the water.

![Step 1 inside Unreal: shape and daylight only. The squares are the placeholder ground](1_shape.jpg)

![Step 2: the waterfall seen across the lake, and from the foot of the cliffs](2_water.jpg)

![Step 3: ground and rock from photo scans. There are no plants yet](3_ground.jpg)

![Step 4, before the jungle was made denser: jungle at the river, the lake, castor plants below the cliffs, and the valley from above](4_plants.jpg)

![Step 5: denser jungle, low sun, colour grading and mountains behind](5_light.jpg)

Corrected on 30 December: towards the sun the picture was one yellow haze and too bright. Less haze, less brightness, darker water, and a dark helper line over the far shore is gone.

![Corrected light: lake towards the sun, lake shore, bamboo](5_light_fixed.jpg)

The river follows the bed that water has cut into the real land. Roads and ditches of the park are smoothed away.

The scripts in `unreal/` build the level inside the editor; nobody has to click anything. The numbers are in `land/valley.json`. The valley floor lies at height 0 and the highest rim at about 1,270 m.

## Order

| Step | What | Done when | State |
| --- | --- | --- | --- |
| 1 | Shape | the land stands in Unreal and its outline looks right from the valley floor and from above | done on 30 December: heights in Unreal agree with the measured data to 1 cm at 7 test points |
| 2 | Water | river, lake and one large waterfall | done on 30 December: river (6 km), lake (500 by 330 m), stream with rapids and a waterfall of about 415 m. The mist at its foot does not show yet; it comes with the light in step 5 |
| 3 | Ground | rock, earth and grass follow slope and height, with hard natural borders | done on 30 December: ten photo-scanned surfaces, rock projected from the side in three sizes so that no repeat shows, dark streaks where rain would run down the walls. No sand yet: the shores are river stones |
| 4 | Plants | the seven zones can be told apart, no bare places | done on 30 December, after the owner found the land empty: jungle is now the normal ground and clearings the exception, trees are larger and closer. 373,000 trees, bamboos, bananas and ferns. Ground on the valley floor with no tree within 15 m: 8 of 100 parts instead of 29; what is left is water, shore, rock and clearings. Grass is made earlier and faster, because it came late when the camera moved |
| 5 | Light | the owner likes the picture | standing since 30 December, to be judged by the owner: low sun from the side, colour grading, and real mountains out to 10 km where the world used to end. The square patch in the lake is gone. Open: the mist on the lake is thin, and the spray at the foot of the waterfall has not been seen in a picture yet |
| 6 | Walk | a figure walks through the valley at 60 frames a second on the RTX 5050 | open. Measured in the editor on 30 December: 17 thousandths of a second for a picture in the bamboo grove, 19 from above; 60 pictures a second need 16.7 |
| 7 | Hanuman, then the story | planned after step 6 | open |

The owner sees a picture after every step, before the next one begins.

## Who does what

Claude Code, on the owner's computer. Codex waits until there is work that can be split.
