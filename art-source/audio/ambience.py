"""The ambience of Vanara Rising: one function per loop, everything made from noise and sines.

Every layer is itself a loop: noise and filters wrap round, slow swells fit the length a whole
number of times, and single events ring over the end into the start.
"""

import numpy as np

import synth as s
from instruments import Loop, cymbal, flute, great_drum, hand_drum, hz, lute, rattle, tabla


def swell(n, rng, low, high, waves):
    """A slow, uneven curve between low and high that joins end to start. waves: its fastest ripple."""
    t = 2 * np.pi * np.arange(n) / n
    curve = sum(np.sin(k * t + rng.uniform(0, 6.283)) / k ** 0.5 for k in rng.choice(np.arange(1, waves + 1), min(4, waves), False))
    curve = (curve - curve.min()) / (curve.max() - curve.min())
    return low + (high - low) * curve


def wide(loop, rng, low, high, slope=1.0, middle=0.4):
    """Band of noise, a different one left and right with a shared part in the middle."""
    shared = s.noise(loop.n, rng, slope)
    sides = np.stack([s.noise(loop.n, rng, slope) for _ in range(2)], axis=1)
    x = middle * shared[:, None] + (1 - middle) * sides
    return s.bandpass(x, low, high, loop.sr, wrap=True)


def wind(loop, rng, low, high, gusts, sharp, gain, pan=0.0):
    """Noise through a wandering resonance. sharp: from a broad rush (1) to a whistle (12)."""
    strength = swell(loop.n, rng, 0.0, 1.0, gusts)
    x = s.sweep(s.noise(loop.n, rng, 1.0), low * (high / low) ** strength, loop.sr, "band", sharp, wrap=True)
    loop.add(x * (0.25 + 0.75 * strength) ** 1.5 * sharp ** 0.5, 0, gain, pan, 0.15)


def scatter(loop, rng, count, make, gain, spread=0.9, room=0.3, start=0.0, stop=None):
    """Drops `count` small sounds at random moments; a few takes are made and reused."""
    takes = [make() for _ in range(min(count, 24))]
    for at in rng.uniform(start, stop or loop.beats, count):
        loop.add(takes[rng.integers(len(takes))], at, gain * rng.uniform(0.15, 1) ** 1.5, rng.uniform(-spread, spread), room)


def bubble(sr, rng, low, high):
    """A bubble in water: a short sine that slides up."""
    n = s.samples(rng.uniform(0.03, 0.09), sr)
    freq = low * (high / low) ** rng.uniform()
    x = s.sine(freq * (1 + rng.uniform(0.1, 0.5) * np.linspace(0, 1, n) ** 2), n, sr)
    return s.fade(x * s.ring(n, sr, n / sr * 1.3), sr, 0.002, 0.008)


def drop(sr, rng, low=1500, high=6000):
    """A raindrop: a tick with hardly any pitch."""
    n = s.samples(0.02, sr)
    return s.fade(s.normalize(s.bandpass(s.noise(n, rng), low, high, sr) * s.ring(n, sr, 0.015, 0.0005)), sr, 0.0005, 0.005)


def crackle(sr, rng):
    n = s.samples(0.03, sr)
    return s.fade(s.normalize(s.bandpass(s.noise(n, rng), 900, 7000, sr) * s.ring(n, sr, rng.uniform(0.006, 0.025), 0.0003)), sr, 0.0003, 0.005)


def chirp(sr, rng, base, notes, length=0.09, slide=0.25):
    """A small bird: a few whistled notes that each slide."""
    out = np.zeros(s.samples(notes * length * 1.5 + 0.1, sr))
    for i in range(notes):
        n = s.samples(length * rng.uniform(0.7, 1.2), sr)
        bow = np.sin(np.pi * np.linspace(0, 1, n))
        freq = base * rng.uniform(0.9, 1.12) * (1 + slide * rng.choice([-1, 1]) * np.linspace(-0.5, 0.5, n))
        s.place(out, s.sine(freq, n, sr) * bow ** 1.5, i * length * 1.5 * sr)
    return out


def rumble(sr, rng, seconds):
    """Distant thunder: brown noise that rolls and dies away."""
    n = s.samples(seconds, sr)
    rolls = np.zeros(n)
    t = np.arange(n) / sr
    for at in np.sort(rng.uniform(0, seconds * 0.5, 6)):
        rolls += np.where(t > at, np.clip((t - at) / 0.12, 0, 1) * np.exp(-(t - at) / (seconds * 0.13)), 0) * rng.uniform(0.4, 1)
    return s.fade(s.normalize(s.lowpass(s.noise(n, rng, 2.0), 170, sr) * rolls), sr, 0.05, seconds * 0.3)


def river(sr, rng):
    loop = Loop(sr, 26)
    flow = swell(loop.n, rng, 0.8, 1.0, 6)[:, None]
    loop.add(wide(loop, rng, 250, 1400) * flow, 0, 0.55, room=0)
    loop.add(wide(loop, rng, 1400, 6000, 1.0, 0.2) * swell(loop.n, rng, 0.5, 1.0, 11)[:, None], 0, 0.35, room=0)
    scatter(loop, rng, 520, lambda: bubble(sr, rng, 350, 1500), 0.3)
    scatter(loop, rng, 90, lambda: bubble(sr, rng, 180, 420), 0.4, 0.6)
    return loop.mix(rng, 0.8, 0.5)


def waterfall(sr, rng):
    loop = Loop(sr, 24)
    loop.add(wide(loop, rng, 45, 350, 1.0, 0.7), 0, 0.9, room=0)
    loop.add(wide(loop, rng, 350, 2500, 0.8), 0, 0.6, room=0.1)
    loop.add(wide(loop, rng, 2500, 9000, 0.5, 0.1) * swell(loop.n, rng, 0.7, 1.0, 13)[:, None], 0, 0.35, room=0)
    scatter(loop, rng, 260, lambda: s.lowpass(drop(sr, rng, 300, 1800), 1500, sr), 0.12)
    return loop.mix(rng, 1.2, 0.5)


def forest(sr, rng):
    loop = Loop(sr, 30)
    wind(loop, rng, 350, 900, 5, 1.0, 0.16)
    leaves = wide(loop, rng, 2200, 7500, 0.6, 0.1) * swell(loop.n, rng, 0.1, 1.0, 7)[:, None] ** 2
    loop.add(leaves, 0, 0.1, room=0)
    birds = [(3400, 3, 0.08, 0.25, -0.7), (2500, 2, 0.16, 0.12, 0.6), (4600, 6, 0.05, 0.4, 0.2), (1900, 1, 0.35, 0.18, -0.3)]
    for base, notes, length, slide, side in birds:
        call = chirp(sr, rng, base, notes, length, slide)
        at = rng.uniform(0, 5)
        while at < loop.beats - 1:
            loop.add(call, at, 0.045 * rng.uniform(0.5, 1), side, 0.8)
            at += rng.choice([0.7, 1.1, 4.5, 7.0]) + rng.uniform(0, 1.5)
    # Crickets: a high tone, chopped 22 times a second, coming in waves.
    t = np.arange(loop.n) / sr
    for tone, side in ((4300, -0.8), (4750, 0.8)):
        beat = np.clip(np.sin(2 * np.pi * s.loop_rate(22, loop.n, sr) * t), 0, 1) ** 2
        loop.add(s.sine(s.loop_rate(tone, loop.n, sr), loop.n, sr) * beat * swell(loop.n, rng, 0, 1, 9) ** 2, 0, 0.012, side, 0.2)
    return loop.mix(rng, 1.6, 0.7)


def night_city(sr, rng):
    loop = Loop(sr, 30)
    loop.add(wide(loop, rng, 60, 260), 0, 0.12, room=0)
    # The murmur of a crowd: many voices, each a string of vowels too blurred to be words.
    vowels = ((620, 1050), (430, 1700), (330, 900), (500, 1400))
    for voice in range(14):
        base = rng.choice([110, 125, 140, 200, 225]) * rng.uniform(0.94, 1.06)
        at = rng.uniform(0, 3)
        while at < loop.beats - 0.5:
            n = s.samples(rng.uniform(0.12, 0.3), sr)
            pitch = base * (1 + 0.12 * np.sin(np.linspace(0, np.pi * rng.uniform(0.5, 2), n)))
            one, two = vowels[rng.integers(4)]
            sound = s.formants(s.saw(pitch, n, sr), ((one, 5, 1.0), (two, 7, 0.4)), sr)
            loop.add(s.fade(sound, sr, 0.03, 0.07), at, 0.035, (voice / 13 - 0.5) * 1.7, 1.2)
            at += n / sr + (rng.uniform(0.6, 3.0) if rng.uniform() < 0.2 else rng.uniform(0.0, 0.08))
    scatter(loop, rng, 170, lambda: crackle(sr, rng), 0.05, 0.6)
    # Music from a far terrace: 48 beats fill the loop exactly.
    beat = loop.beats / 48
    drums, bells, sa = tabla(sr, rng, 277.18), cymbal(sr, rng), 277.18
    for i in range(48):
        far = []
        if i % 4 == 0 or i % 8 == 3:
            far.append((drums["ge"][i % 3], 0.05))
        if i % 2 == 1 or i % 8 == 4:
            far.append((drums["na"][i % 3], 0.03))
        if i % 8 == 6:
            far.append((bells[0], 0.01))
        if i % 16 < 11 and i % 3 != 2:
            far.append((lute(hz(sa, (0, 2, 4, 5, 7, 9, 10), (4, 5, 4, 2, 3, 1, 2, 0)[(i // 2) % 8]), sr, rng, 1.2, 0.4, 0.1), 0.035))
        for sound, gain in far:
            loop.add(s.lowpass(sound, 1300, sr), i * beat, gain, 0.45, 1.5)
    return loop.mix(rng, 2.2, 0.6)


def rain(sr, rng):
    loop = Loop(sr, 26)
    loop.add(wide(loop, rng, 900, 9000, 0.7, 0.2) * swell(loop.n, rng, 0.8, 1.0, 8)[:, None], 0, 0.4, room=0)
    loop.add(wide(loop, rng, 150, 900), 0, 0.2, room=0)
    scatter(loop, rng, 2600, lambda: drop(sr, rng), 0.6, 1.0, 0.1)
    scatter(loop, rng, 260, lambda: bubble(sr, rng, 600, 2200), 0.2, 0.8)
    return loop.mix(rng, 0.7, 0.4)


def snow_wind(sr, rng):
    loop = Loop(sr, 30)
    wind(loop, rng, 220, 700, 6, 1.2, 0.5)
    wind(loop, rng, 500, 1150, 8, 8, 0.12, -0.6)
    wind(loop, rng, 750, 1700, 9, 11, 0.07, 0.6)
    # Dry snow blowing past.
    loop.add(wide(loop, rng, 5000, 12000, 0.0, 0.1) * swell(loop.n, rng, 0.0, 1.0, 12)[:, None] ** 2, 0, 0.09, room=0)
    return loop.mix(rng, 2.0, 0.6)


def cave(sr, rng):
    loop = Loop(sr, 30)
    loop.add(wide(loop, rng, 40, 170, 1.5, 0.6) * swell(loop.n, rng, 0.6, 1.0, 4)[:, None], 0, 0.5, room=0.2)
    wind(loop, rng, 140, 300, 4, 5, 0.12)
    takes = [bubble(sr, rng, 700, 1900) for _ in range(6)]
    for i, at in enumerate(np.sort(rng.uniform(0, loop.beats, 17))):
        side = rng.uniform(-0.8, 0.8)
        loop.add(takes[i % 6], at, rng.uniform(0.05, 0.16), side, 1.6)
        if i % 3 == 0:
            loop.add(takes[(i + 1) % 6], at + 0.14, 0.05, side, 1.6)
    return loop.mix(rng, 4.5, 0.55)


def ocean(sr, rng):
    loop = Loop(sr, 30)
    t = np.arange(loop.n) / sr
    loop.add(wide(loop, rng, 40, 300, 1.2, 0.6), 0, 0.35, room=0)
    for at, size, side in ((0.0, 1.0, -0.3), (7.6, 0.75, 0.35), (14.8, 0.95, 0.0), (22.9, 0.7, -0.4)):
        # A wave gathers, breaks and draws back over the sand with a brighter hiss.
        since = (t - at) % loop.beats
        body = np.interp(since, [0, 2.6, 3.2, 5.5, 9.5, 30], [0, 0.45, 1, 0.4, 0, 0]) ** 1.3
        hiss = np.interp(since, [0, 2.9, 3.6, 6.5, 11, 30], [0, 0, 0.8, 0.5, 0, 0]) ** 1.3
        loop.add(s.bandpass(s.noise(loop.n, rng, 1.0), 90, 1300, sr, wrap=True) * body, 0, 0.75 * size, side, 0.1)
        loop.add(s.bandpass(s.noise(loop.n, rng, 0.5), 1300, 8500, sr, wrap=True) * hiss, 0, 0.4 * size, -side, 0.1)
    return loop.mix(rng, 1.0, 0.5)


def storm(sr, rng):
    loop = Loop(sr, 30)
    loop.add(wide(loop, rng, 700, 8000, 0.8, 0.2) * swell(loop.n, rng, 0.55, 1.0, 9)[:, None], 0, 0.32, room=0)
    loop.add(wide(loop, rng, 45, 260, 1.2, 0.6) * swell(loop.n, rng, 0.4, 1.0, 7)[:, None], 0, 0.5, room=0)
    wind(loop, rng, 250, 850, 8, 1.5, 0.45)
    wind(loop, rng, 450, 1200, 11, 7, 0.1, 0.5)
    scatter(loop, rng, 1200, lambda: drop(sr, rng), 0.45, 1.0, 0.1)
    for at, seconds, gain, side in ((4.0, 7, 0.9, -0.5), (15.5, 9, 1.3, 0.3), (24.5, 6, 0.7, 0.6)):
        loop.add(rumble(sr, rng, seconds), at, gain, side, 0.5)
    return loop.mix(rng, 2.5, 0.6)


def high_wind(sr, rng):
    loop = Loop(sr, 28)
    loop.add(wide(loop, rng, 60, 500, 1.0, 0.3) * swell(loop.n, rng, 0.6, 1.0, 9)[:, None], 0, 0.5, room=0)
    wind(loop, rng, 400, 1500, 10, 1.0, 0.5, -0.4)
    wind(loop, rng, 350, 1300, 12, 1.0, 0.5, 0.4)
    # Cloth snapping in the wind.
    flap = swell(loop.n, rng, 0, 1, 14) ** 2 * (0.5 + 0.5 * s.sine(s.loop_rate(11, loop.n, sr), loop.n, sr)) ** 2
    loop.add(s.bandpass(s.noise(loop.n, rng, 1.0), 120, 700, sr, wrap=True) * flap, 0, 0.35, 0.1, 0)
    return loop.mix(rng, 1.2, 0.6)


# id: (function, loudness in LUFS)
PIECES = {
    "river": (river, -25), "waterfall": (waterfall, -22), "forest": (forest, -29), "night_city": (night_city, -27),
    "rain": (rain, -24), "snow_wind": (snow_wind, -25), "cave": (cave, -29), "ocean": (ocean, -24),
    "storm": (storm, -21), "high_wind": (high_wind, -23),
}
