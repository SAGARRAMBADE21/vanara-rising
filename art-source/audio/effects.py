"""Render Vanara Rising's mono one-shots. Run with game/audio/sfx as output."""
import argparse
from pathlib import Path
from zlib import crc32

import numpy as np

import synth as s


SR = 44100


def scatter(out, rng, count, start, end, material):
    """Individual splashes, fragments and sparks at the scale of a few ms."""
    for at in rng.uniform(start, end, count):
        duration = rng.uniform(.018, .075)
        n = s.samples(duration, SR)
        if material == "water":
            hz = rng.uniform(440, 2400)
            grain = s.sine(np.linspace(hz, hz * 1.75, n), n, SR)
        elif material == "stone":
            hz = rng.uniform(350, 1800)
            grain = s.modal([hz, hz * 2.7, hz * 4.2], [.7, .6, .3],
                            [duration, .04, .016], n, SR, rng)
        else:
            hz = rng.uniform(800, 4900)
            grain = s.normalize(s.resonate(s.noise(n, rng), hz, 1.2, SR))
        grain *= s.ring(n, SR, duration, .0006)
        s.place(out, grain, at * SR, rng.uniform(.12, .6) * (1 - .7 * at / end))


def step(name, pitch, rng):
    # Heel and toe impacts share the weight of the character across surfaces.
    out = s.drum(93 * pitch, .34, SR, rng, decay=.19, bend=.8, tone=.3, slap=.12)
    toe = rng.uniform(.048, .089)
    s.place(out, s.drum(123 * pitch, .2, SR, rng, decay=.16), toe * SR, .45)
    n = len(out)
    grit = s.noise(n, rng)
    if name == "step_wood":
        board = s.modal(np.array([177, 395, 634, 1450]) * pitch, [.65, .5, .36, .31],
                        [.42, .32, .21, .09], n, SR, rng)
        out += board
        s.place(out, board, toe * SR, .3)
    elif name == "step_water":
        out += s.normalize(s.bandpass(grit, 500, 4700, SR)) * s.ring(n, SR, .47, .012)
        scatter(out, rng, 22, .015, .26, "water")
    elif name == "step_rock":
        out += 1.3 * grit * s.ring(n, SR, .07)
        scatter(out, rng, 10, 0, .12, "stone")
    elif name == "step_snow":
        # A squeak as the snow compacts, with a softer second crunch.
        sweep = s.sweep(grit, np.linspace(700, 2300, n), SR, "band", 3)
        out += s.normalize(sweep) * s.adsr(n, SR, .045, .1, .5, .18)
        scatter(out, rng, 85, .01, .19, "ice")
    else:
        out += s.highpass(grit, 1900, SR) * s.ring(n, SR, .4, .028)
        scatter(out, rng, 27, 0, .16, "leaf")
    return out


def rush(name, pitch, rng):
    # Time to pass the listener, total duration, and brightest part of the pass.
    peak, seconds, bright = {
        "swing_light": (.092, .28, 3400), "swing_heavy": (.17, .49, 1400),
        "dodge": (.07, .4, 2600), "arrow": (.11, .47, 6400),
        "leap": (.049, 1.12, 2200),
    }[name]
    n = s.samples(seconds, SR)
    air = s.noise(n, rng, 1)
    speed = s.envelope(n, SR, [(0, 0), (peak, 1), (seconds, 0)]) ** 2
    out = s.sweep(air, 130 + bright * pitch * speed, SR) * speed
    out += s.sweep(air, np.linspace(bright, 160, n) * pitch * .45, SR, "band", 3) * speed
    if name == "arrow":
        out += .09 * s.sine(np.linspace(2400, 850, n) * pitch, n, SR) * speed
        out += .37 * s.pluck(143 * pitch, seconds, SR, rng, decay=.17, bright=.78)
    elif name == "leap":
        out += .6 * s.drum(56 * pitch, seconds, SR, rng, decay=.64, bend=1.4)
        out += .15 * s.sine(np.linspace(210, 780, n) * pitch, n, SR) * speed
    elif name == "dodge":
        s.place(out, step("step_grass", pitch, rng), .17 * SR, .24)
    else:
        out += .11 * s.sine(np.linspace(bright / 6, 70, n) * pitch, n, SR) * speed
    return out


def impact(name, pitch, rng):
    freq, decay = {
        "hit_flesh": (81, .32), "hit_armor": (110, .38), "block": (131, .28),
        "parry": (164, .71), "gada_slam": (49, 1.34),
        "land_soft": (82, .37), "land_hard": (58, .83), "boulder": (70, 1.62),
    }[name]
    out = s.drum(freq * pitch, decay, SR, rng, decay=decay, bend=1.25, tone=.38, slap=.51)
    n = len(out)
    if name in ("hit_armor", "block", "parry"):
        # Muted shield, rattling plates, or a bright sustained counter.
        base = {"hit_armor": 438, "block": 296, "parry": 765}[name]
        modes = np.array([1, 1.47, 2.31, 3.76, 5.53, 7.8]) * base * pitch
        metal = s.modal(modes, [.6, .45, .4, .5, .31, .24],
                        decay * np.array([1.25, .8, 1.1, .65, .54, .31]), n, SR, rng)
        out += metal
        if name == "parry":
            s.place(out, s.bell(1536 * pitch, .6, SR, rng, decay=1), .034 * SR, .86)
        elif name == "hit_armor":
            s.place(out, metal, rng.uniform(.024, .04) * SR, .45)
    elif name == "hit_flesh":
        slap = s.bandpass(s.noise(n, rng), 440, 3800, SR)
        out += s.normalize(slap) * s.ring(n, SR, .19, .009)
        s.place(out, s.drum(161 * pitch, .2, SR, rng, decay=.16), .023 * SR, .6)
    else:
        scatter(out, rng, 20, .018, decay * .53, "leaf" if name == "land_soft" else "stone")
        if name == "gada_slam":
            out += .67 * s.bell(239 * pitch, decay, SR, rng, decay=1.6)
        if name == "boulder":
            for i in range(6):
                knock = s.drum(rng.uniform(50, 100), .5, SR, rng, decay=.42, slap=.63)
                s.place(out, knock, (.12 + i * .18 + rng.uniform(0, .1)) * SR, .8 - .1 * i)
        if name != "land_soft":
            dust = s.normalize(s.bandpass(s.noise(n, rng, 1.5), 38, 490, SR))
            out += dust * s.ring(n, SR, 1.8 * decay, .033)
    return s.soft_clip(out, 1.25)


def voice(name, pitch, rng):
    if name == "watcher_hum":
        n = s.samples(1.73, SR)
        freq = pitch * (94 + 6 * s.sine(1.4, n, SR))
        out = s.harmonics(freq, [1, .8, .3, .25], n, SR)
        out += .52 * s.sine(freq * 3.06, n, SR)
        out += .44 * s.sine(freq * 5.5, n, SR)
        return out * s.adsr(n, SR, .19, .35, .7, .48)

    # A rough, breathing source opens from a closed throat into a vowel.
    seconds, hz, formants = {
        "raider_shout": (.69, 139, (750, 1190, 2570)),
        "brute_roar": (1.46, 72, (495, 872, 1830)),
        "wolf_growl": (1.15, 57, (340, 1460, 2870)),
        "wolf_bite": (.31, 125, (510, 1520, 3190)),
    }[name]
    n = s.samples(seconds, SR)
    breath = s.noise(n, rng)
    rough = s.normalize(s.lowpass(breath, 95, SR))
    open_mouth = s.envelope(n, SR, [(0, 0), (.19 * seconds, 1), (.44 * seconds, .86),
                                     (.65 * seconds, .95), (seconds, 0)])
    freq = hz * pitch * (.77 + .61 * open_mouth + .21 * rough)
    source = s.saw(freq, n, SR) + .48 * s.saw(freq * .494, n, SR)
    source += breath * (.57 if name == "raider_shout" else 1.7)
    source *= 1 + .32 * s.sine(freq * .3, n, SR) + .4 * rough
    out = s.sweep(source, formants[0] * (.56 + .44 * open_mouth), SR, "band", 5)
    out += .74 * s.resonate(source, formants[1], 7, SR)
    out += .27 * s.resonate(source, formants[2], 9, SR)
    out = s.soft_clip(out, 2.4) * open_mouth
    if name == "wolf_bite":
        snap = s.drum(235 * pitch, .14, SR, rng, decay=.09, slap=1)
        s.place(out, snap, .15 * SR, 1.3)
        out *= s.envelope(n, SR, [(.15, 1), (.18, .1), (.31, 0)])
    return out


def conch(name, pitch, rng):
    n = s.samples(rng.uniform(3.65, 4.2), SR)
    length = n / SR
    air = s.noise(n, rng)
    pressure = s.envelope(n, SR, [(0, 0), (.18, .45), (.52, .97), (1.4, .78),
                                   (length - .92, 1), (length - .45, .72), (length, 0)])
    vibrato = .004 * s.sine(rng.uniform(4.1, 5.2), n, SR)
    freq = 203 * pitch * (.89 + .115 * pressure + vibrato + .005 * s.normalize(s.lowpass(air, 13, SR)))
    tone = s.harmonics(freq, [1, .68, .49 * pressure, .32 * pressure, .14, .12, .08], n, SR)
    out = s.soft_clip(tone, 1.12) * pressure
    out += .18 * s.bandpass(air, 380, 2400, SR) * np.sqrt(pressure)
    return out


def cue(name, pitch, rng):
    if name == "bell":
        return s.bell(492 * pitch, 3.3, SR, rng, decay=4.5, bright=.48)
    if name == "leap_charge":
        n = s.samples(1.1, SR)
        rise = np.linspace(0, 1, n) ** 1.5
        out = s.sweep(s.noise(n, rng, 1), 250 + 4700 * rise, SR)
        out += .17 * s.harmonics(pitch * (84 + 188 * rise), [1, .5, .3, .1], n, SR)
        return out * (.12 + rise) * s.adsr(n, SR, .08, .1, 1, .12)
    # Short, consistent tonal gestures for menu navigation and rewards.
    duration, gap, notes = {
        "ui_move": (.104, 0, [660]), "ui_accept": (.31, .061, [550, 825]),
        "ui_back": (.25, .055, [550, 367]), "pickup": (.58, .07, [880, 1320]),
        "heal": (1.55, .143, [330, 495, 660, 990]),
    }[name]
    out = np.zeros(s.samples(duration, SR))
    for i, hz in enumerate(notes):
        at = s.samples(i * gap, SR)
        n = len(out) - at
        tone = s.harmonics(hz, [1, .23, .1], n, SR)
        if name in ("pickup", "heal"):
            tone += s.bell(hz, n / SR, SR, rng, decay=duration, bright=.39)
        s.place(out, tone * s.ring(n, SR, n / SR, .006), at, .9 ** i)
    if name == "heal":
        out += .46 * s.sine(165, len(out), SR) * s.adsr(len(out), SR, .27, .25, .62, .8)
    return out


def elements(name, pitch, rng):
    seconds = {"ember_burst": .84, "fire_crackle": 2.3, "thunder": 4.4}[name]
    n = s.samples(seconds, SR)
    air = s.noise(n, rng, 1)
    if name == "thunder":
        out = s.normalize(s.bandpass(air, 36, 170, SR))
        out *= s.envelope(n, SR, [(0, 0), (.08, .8), (.59, .43), (.95, .72),
                                   (1.47, .23), (2.12, .41), (4.4, 0)])
        for at in [0, .045, .129, .38, 1.14]:
            crack = s.normalize(s.lowpass(s.noise(SR, rng), 2400 / (1 + 6 * at), SR))
            s.place(out, crack * s.ring(SR, SR, .81), at * SR, 1.42 / (1 + 3 * at))
        return out
    if name == "ember_burst":
        out = s.sweep(air, np.linspace(7400, 180, n) * pitch, SR) * s.ring(n, SR, 1.5, .042)
        out += .33 * s.drum(102, seconds, SR, rng, decay=.49)
        scatter(out, rng, 39, .032, .75, "spark")
    else:
        out = .33 * s.lowpass(air, 720, SR) * s.adsr(n, SR, .1, .21, .8, .33)
        for at in rng.uniform(.04, 2, 14):
            scatter(out, rng, rng.integers(2, 11), at, at + .095, "spark")
    return out


# Target loudness in LUFS, before the peak limiter. Keep repeated cues quiet.
EFFECTS = [
    (step, -25, "step_grass step_rock step_water step_snow step_wood"),
    (rush, -21, "swing_light swing_heavy dodge arrow"),
    (rush, -17, "leap"),
    (impact, -18, "hit_flesh hit_armor block parry land_hard boulder"),
    (impact, -15, "gada_slam"),
    (impact, -23, "land_soft"),
    (voice, -18, "raider_shout brute_roar wolf_growl wolf_bite watcher_hum"),
    (conch, -18, "conch"),
    (cue, -20, "bell leap_charge"),
    (cue, -25, "ui_move ui_accept ui_back"),
    (cue, -22, "pickup heal"),
    (elements, -20, "ember_burst thunder"),
    (elements, -27, "fire_crackle"),
]
ROOM = {"conch": 2.1, "bell": 1.7, "watcher_hum": 1.4, "heal": 1.2,
        "gada_slam": .86, "thunder": 1.55, "brute_roar": .77, "raider_shout": .5}


def render(folder):
    folder.mkdir(parents=True, exist_ok=True)
    count = 0
    for make, target, names in EFFECTS:
        for name in names.split():
            variants = 1 if name.startswith("ui_") or name in ("pickup", "heal") else 3
            for i in range(1, variants + 1):
                path = folder / f"{name}_{i}.wav"
                rng = np.random.default_rng(crc32(path.name.encode()))
                pitch = 1 + (i - 2) * (.014 if name in ("bell", "conch") else .057)
                out = make(name, pitch, rng)
                out = s.fade(s.highpass(out, 30, SR), SR, .001, .025)
                if name in ROOM:
                    out = s.reverb(out, SR, rng, seconds=ROOM[name], mix=.26)
                out *= s.db(target - s.loudness(out, SR))
                out = s.limit(out, .86, SR, seconds=.009)
                # Release the playback slot once the reverb falls below -70 dB.
                if name in ROOM:
                    last = np.flatnonzero(np.abs(out) > s.db(-70))[-1]
                    out = out[:last + s.samples(.04, SR)]
                s.write_wav(path, s.fade(out, SR, .0005, .006), SR)
                count += 1
    print(f"Wrote {count} mono WAVs to {folder}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    render(parser.parse_args().folder)
