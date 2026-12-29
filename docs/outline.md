# Outline

The fixed names every part of the game uses. The story project turns this into the full story and dialogue. Ids must stay as they are written here.

The journey runs from north to south, like the search for Sita: snow in the north, the ocean in the south.

## Chapters

### `ch1_river`: The River at Dawn
Zone `pampa_river`, mood `dawn`. Hanuman offers water to the sun, crosses a gorge on the branch of a giant tree and reaches the old courtyard on Rishyamuka hill. Two strangers with bows have been seen by the lake.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `pray` | interact | `sun_offering` | starts with dialogue `ch1_wake` |
| `branch` | reach | `great_branch` | sprint and jump |
| `courtyard` | reach | `rishyamuka_court` | the great leap, first use |
| `scouts` | clear | `scouts` | first fight: one raider, then two |
| `strangers` | talk | `ch1_strangers` | Rama and Lakshmana |
| `proof` | event | `rama_test` | one arrow through seven sal trees, beside the bones of the buffalo demon Dundubhi |
| `vow` | interact | `vow_fire` | dialogue `ch1_vow`, the friendship of Rama and Sugriva |

### `ch2_forest`: The Shrine Under the Falls
Zone `matanga_forest`, mood `forest`. Sugriva has lost the first duel, because Rama could not tell the brothers apart. A garland of gajapushpi flowers will mark him.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `enter` | reach | `matanga_forest` | starts with `ch2_after_first_duel` |
| `tiger` | interact | `tiger` | a tiger that lets Hanuman pass |
| `flowers` | collect ×5 | `gajapushpi` | |
| `raiders` | clear | `raiders_forest` | raider, raider, spear |
| `offering` | interact | `shrine_linga` | water and bilva leaves at the shrine. Teaches `focus` |

### `ch3_kishkindha`: Two Brothers
Zone `kishkindha`, mood `night_city`. The cave city: waterfalls, lamps, music, a feast. Then the duel. **The player controls Sugriva in the duel.** Vali is not killed by the player: Rama's arrow ends it, and Vali has the last word with dignity.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `gate` | reach | `kishkindha_gate` | |
| `feast` | reach | `feast_terrace` | |
| `tara` | talk | `ch3_tara` | Tara has guessed who stands behind Sugriva |
| `duel` | clear | `vali_duel` | ends with `ch3_vali_last_words` |
| `crown` | interact | `throne` | `ch3_crown` |

### `ch4_muster`: The Call to the Four Quarters
Moods `monsoon`, then `snow`, `bear_grove`, `cliffs`, `muster`. The rains have passed and Sugriva has forgotten his promise. Hanuman reminds him and carries the call.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `remind` | talk | `ch4_remind` | |
| `wolves` | clear | `wolves_snow` | zone `snow_pass`, three shade wolves |
| `snow_conch` | interact | `conch_snow` | |
| `grove` | clear | `brute_grove` | zone `bear_grove`, brute and two raiders |
| `bear_conch` | interact | `conch_bears` | Jambavan, `ch4_jambavan` |
| `cliffs` | reach | `red_cliffs_top` | climbing and leaping race |
| `cliff_conch` | interact | `conch_cliffs` | Angada, `ch4_angada` |
| `rally` | event | `army_rally` | zone `muster_field`, the army stands together |

### `ch5_cave`: The Cave of Eyes
Zone `cave`, mood `cave`. The southern party is lost and thirsty. Birds with wet wings fly out of a dark hole.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `mouth` | reach | `cave_mouth` | |
| `lamps` | interact ×3 | `cave_lamp` | |
| `watcher` | clear | `watcher` | white eyes in the dark |
| `ascetic` | talk | `ch5_swayamprabha` | |
| `out` | interact | `cave_gate` | she leads them out with their eyes closed |

### `ch6_sampati`: The One Who Saw
Zone `southern_cliffs`, moods `golden`, then `ashoka`. Sampati, the great vulture whose wings burned when he shielded his brother Jatayu from the sun.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `ledge` | reach | `sampati_ledge` | |
| `sampati` | talk | `ch6_sampati` | |
| `vision` | event | `vision_ashoka` | Sita beneath the tree, guarded, unafraid |
| `wings` | talk | `ch6_wings` | his wings grow back |

### `ch7_leap`: The Leap
Zones `southern_shore`, `mahendra`, moods `storm`, then `clouds`. A hundred yojanas of ocean. Jambavan reminds Hanuman who he is. A rakshasa host under the general Vikataksha (our own character) tries to stop the leap.

| Step | Type | Target | Notes |
| --- | --- | --- | --- |
| `council` | talk | `ch7_council` | who can cross? |
| `remember` | talk | `ch7_remember` | Hanuman remembers. His strength returns |
| `host` | clear | `shore_host` | the army fights beside him |
| `general` | clear | `vikataksha` | two phases |
| `peak` | reach | `mahendra_peak` | |
| `leap` | interact | `leap_stone` | |
| `flight` | event | `flight_done` | flying over the clouds. Visions of what is to come: carrying the mountain through the storm |

## Moods

`dawn`, `forest`, `night_city`, `monsoon`, `snow`, `bear_grove`, `cliffs`, `muster`, `cave`, `golden`, `ashoka`, `storm`, `clouds`.

## Items

`gajapushpi` (flower), `bilva` (leaf), `lotus` (heals), `mango` (heals a little), `ember_shard` (from fallen rakshasas, strengthens the gada).

## Growth

- Start: strikes, dodge, guard, small leap.
- After `ch2_forest`: `focus`, healing with prana.
- After `ch4_muster`: the shoulder charge on sprint and light attack.
- After `ch7_leap` / `remember`: full stature. Longer leap, stronger gada, ground shock.
