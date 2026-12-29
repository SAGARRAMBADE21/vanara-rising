# vr-story

Files: `review/story.md`, `game/data/quests.json`, `game/data/dialogue/`, `game/data/codex.json`, `game/data/check_data.py`.

This Space has very little disk left (under 300 MB). Clone nothing else, install nothing, don't download Godot. Python 3 is enough.

- `review/story.md`: the full story of the seven chapters in our own words, based on the Kishkindha Kand of the Valmiki Ramayana and the outline. Say plainly at the end where the game differs from the source, for example the shore battle and the general Vikataksha, who is our own character, and Hanuman helping in places where the source has others.
- `game/data/quests.json`: every step of the outline, with the exact ids, in the format of the contracts. Step texts of at most nine words.
- `game/data/dialogue/ch1_river.json` to `ch7_leap.json`: every dialogue id in the outline, plus `ch1_wake`, `ch2_after_first_duel`, `ch2_offering`, `ch3_gate`, `ch3_vali_last_words`, `ch4_wolves`, `ch4_rally`, `ch5_mouth`, `ch5_after_watcher`, `ch6_vision`, `ch7_general`, `ch7_leap_stone`, `ch7_visions`, `ch7_end`. Three to nine lines each, at most 24 words a line.
- `game/data/codex.json`: `[{"id","title","text","unlock"}]`, about 24 entries of 40 to 80 words on people, places, creatures and things. `unlock` is a chapter or step flag.
- `check_data.py`: checks the format, that every id in the quests has its dialogue, line lengths, allowed speakers, no doubles. Exit code 1 on a fault.

Voice: clear, grave, warm English with short sentences. No modern jokes, no archaic "thee". Respect for everyone in it, Vali and Tara too. Rama's hidden arrow is questioned honestly, as in the source. Sanskrit words only where they carry meaning, spelled simply (gada, vanara, rakshasa). Do not copy sentences from a translation or a film.
