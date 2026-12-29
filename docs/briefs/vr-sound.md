# vr-sound

Files: `game/audio/`, `art-source/audio/`, `game/tests/test_audio*.gd`.

All sound is original and made by Python scripts in `art-source/audio/` (Python 3 with numpy, and only the standard library beside it). If numpy is missing, use `python3 -m venv` and pip install numpy in `/tmp`, nothing else. No samples from anywhere. No melody taken from a film, a trailer or a known song.

- `synth.py`: oscillators, filtered noise, envelopes, Karplus-Strong strings, modal bells and drums, simple reverb and stereo.
- **Effects** as 44.1 kHz 16-bit mono WAV in `game/audio/sfx/`, three variants each where it helps, names `<id>_<n>.wav`: `step_grass step_rock step_water step_snow step_wood`, `swing_light swing_heavy`, `hit_flesh hit_armor block parry`, `gada_slam`, `leap_charge leap land_soft land_hard`, `dodge`, `ember_burst`, `raider_shout brute_roar wolf_growl wolf_bite watcher_hum`, `arrow`, `conch` (a long, warm conch call), `bell`, `fire_crackle`, `thunder`, `ui_move ui_accept ui_back`, `pickup`, `heal`, `boulder`.
- **Ambience** loops, 20 to 30 s, no audible seam, in `game/audio/ambience/`: `river waterfall forest night_city rain snow_wind cave ocean storm high_wind`.
- **Music** loops, 60 to 90 s, in `game/audio/music/`: `dawn` (tanpura drone, slow flute-like line, soft bells), `forest`, `night_city` (plucked strings, hand drums), `duel` (fast low drums, driving), `muster` (great drums, conch, rising), `cave` (low drone, single bells), `ashoka` (sorrowful, few notes), `battle`, `flight` (open, triumphant), `title`. Make them in modes that fit (Bhairav for dawn, Malkauns for the cave) with original phrases.
- Ambience and music as mono or stereo 32 kHz. Ogg Vorbis if an encoder is already on the machine, else WAV with IMA ADPCM import settings. All sound together under 60 MB in the repo.
- `sound_service.gd` (autoload `Sound`): makes the buses Master, Music, Effects, Ambience, Voice, Warnings in code, follows the volume settings, plays `Events.sfx` from a pool of 24 `AudioStreamPlayer3D`, picks a variant with a small change in pitch, warnings duck the ambience, crossfades music and ambience over 2.5 s. `set_ambience(ids: Array[StringName])`. `Events.music(id)`. Footsteps: `footstep(surface, position, speed)`. A missing file is skipped with one warning.
- `moods.json`: mood id to music and ambience, for every mood in the outline.
- `check_audio.py`: no clipping, no silence, no click at the loop seam, length and size limits.
