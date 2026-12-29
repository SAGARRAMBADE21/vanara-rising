"""Instruments and the loop they are played into, for music.py and ambience.py."""

import numpy as np

import synth as s


def friendly(n):
    """The nearest length with small prime factors only; the FFT is many times slower on the others."""
    def small(m):
        for p in (2, 3, 5, 7, 11, 13):
            while m % p == 0:
                m //= p
        return m == 1
    return next(m for d in range(n) for m in (n - d, n + d) if small(m))


class Loop:
    """A stereo loop that is filled in beats. Whatever rings past the end comes back at the start."""

    def __init__(self, sr, beats, bpm=60.0):
        self.sr, self.beats = sr, beats
        self.n = friendly(s.samples(beats * 60.0 / bpm, sr))
        self.beat = self.n / sr / beats
        self.dry = np.zeros((self.n, 2))
        self.wet = np.zeros((self.n, 2))
        self.takes = {}

    def take(self, key, make, rng, count):
        """Plays a note at most `count` times and then picks among those takes: repeats cost no time."""
        takes = self.takes.setdefault(key, [])
        if len(takes) < count:
            takes.append(make())
            return takes[-1]
        return takes[rng.integers(count)]

    def add(self, x, at=0.0, gain=1.0, pan=0.0, room=0.3):
        """x is mono or stereo, room is how much of it goes to the reverb."""
        if x.ndim == 1:
            x = s.pan(x, pan)
        start = at * self.beat * self.sr
        s.place(self.dry, x, start, gain, wrap=True)
        if room:
            s.place(self.wet, x, start, gain * room, wrap=True)

    def rhythm(self, sounds, pattern, rng, start, stop, step=0.25, gain=1.0, pan=0.0, room=0.3):
        """Repeats a pattern of digits (0-9, how hard) and dots (rest), one per step, from start to stop."""
        for i in range(int(round((stop - start) / step))):
            hard = pattern[i % len(pattern)]
            if hard not in ".0":
                late = rng.normal(0, 0.004) / self.beat
                force = (int(hard) / 9) ** 1.4 * rng.uniform(0.88, 1.0)
                self.add(sounds[rng.integers(len(sounds))], start + i * step + late, gain * force, pan, room)

    def mix(self, rng, seconds=2.5, damping=0.5):
        out = self.dry + s.reverb(self.wet, self.sr, rng, seconds, 1.0, damping, 0.02, wrap=True)
        return s.highpass(out, 28, self.sr, wrap=True)


# --- Notes ----------------------------------------------------------------------

def hz(sa, raga, degree):
    """Frequency of a step of the raga above sa; steps below 0 and past the octave go on."""
    octave, step = divmod(degree, len(raga))
    return sa * 2 ** (octave + raga[step] / 12)


def phrase(sa, raga, steps, beat):
    """(degree or None, beats, level=1) in a row, to (start, length, frequency, level) in seconds."""
    notes, at = [], 0.0
    for degree, beats, *level in steps:
        if degree is not None:
            notes.append((at, beats * beat, hz(sa, raga, degree), level[0] if level else 1.0))
        at += beats * beat
    return notes


def smooth(x, sr, seconds):
    """Running average that only looks back, so a step becomes a slope of that length."""
    k = max(2, s.samples(seconds, sr))
    shape = np.hanning(k + 2)[1:-1]
    padded = np.concatenate([np.full(k, x[0]), x])
    size = s.fast_length(len(padded) + k)
    y = np.fft.irfft(np.fft.rfft(padded, size) * np.fft.rfft(shape / shape.sum(), size), size)
    return y[k:k + len(x)]


def contour(notes, sr, rng, glide=0.08, attack=0.08, release=0.3, vibrato=0.15, rate=5.2):
    """Pitch and strength curves of a sung or blown line. vibrato is in semitones."""
    n = friendly(s.samples(max(at + length for at, length, _, _ in notes) + release + attack, sr))
    # These curves are slow, so they are worked out at a sixteenth of the sample rate.
    slow, m = sr / 16, n // 16 + 2
    pitch, level, shake = np.full(m, np.log2(notes[0][2])), np.zeros(m), np.zeros(m)
    for at, length, freq, loud in notes:
        a, b = s.samples(at, slow), s.samples(at + length, slow)
        pitch[a:] = np.log2(freq)
        level[a:b] = loud
        level[max(a, b - s.samples(0.04, slow)):b] *= 0.55
        shake[a:b] = np.clip((np.arange(b - a) / slow - 0.3) / 0.6, 0, 1)
    level[0] = 0
    drift = smooth(rng.normal(0, 1, m // 25 + 1).repeat(25)[:m], slow, 0.25)
    wobble = np.sin(2 * np.pi * (s.cycles(rate * (1 + 0.08 * drift), m, slow) + rng.uniform()))
    bend = vibrato * smooth(shake, slow, 0.2) * wobble + 0.04 * drift
    freq = 2 ** (smooth(pitch, slow, glide) + bend / 12)
    strength = smooth(level, slow, attack)
    if release > attack:
        strength = np.maximum(strength, smooth(strength, slow, release) * 0.9)
    at = np.arange(n) / 16
    freq, strength = (np.interp(at, np.arange(m), curve) for curve in (freq, np.maximum(strength, 0)))
    return n, freq, s.fade(strength, sr, 0.001, min(release, 0.2))


# --- Blown, bowed and sung lines ----------------------------------------------------

def flute(notes, sr, rng, breath=0.5, **shape):
    n, freq, level = contour(notes, sr, rng, **{"glide": 0.09, "attack": 0.09, **shape})
    tone = s.harmonics(freq, [1.0, 0.32 * level, 0.2 * level ** 2, 0.07 * level ** 2, 0.03 * level ** 2], n, sr)
    air = s.noise(n, rng, 0.5)
    air = s.sweep(air, freq * 2, sr, "band", 1.5) * 1.2 + s.bandpass(air, 2500, 7000, sr) * 0.25
    return (tone + breath * air) * level * 0.7


def bowed(notes, sr, rng, bright=0.5, **shape):
    """One bowed string, between a sarangi and a cello."""
    n, freq, level = contour(notes, sr, rng, **{"glide": 0.07, "attack": 0.16, **shape})
    raw = s.saw(freq, n, sr, rng.uniform()) + 0.25 * s.noise(n, rng, 0.5) * level
    body = s.formants(raw, ((290, 3, 0.6), (480, 4, 0.7), (760, 4, 0.5), (1350, 3, 0.5), (2600, 2.5, 0.45 * bright)), sr, 0.35)
    return s.lowpass(body, 1400 + 4200 * bright, sr) * level * 0.6


def singer(notes, sr, rng, vowel=(620, 1050, 2500), **shape):
    n, freq, level = contour(notes, sr, rng, **{"glide": 0.12, "attack": 0.3, "release": 0.6, "vibrato": 0.22, **shape})
    raw = s.saw(freq, n, sr, rng.uniform()) + 0.5 * s.noise(n, rng, 1.0)
    return s.formants(raw, ((250, 0.7, 0.1), *zip(vowel, (5, 7, 9), (1.0, 0.6, 0.28))), sr) * level


def conch(notes, sr, rng, **shape):
    """Shankha: slides up into the note, bright only when blown hard."""
    n, freq, level = contour(notes, sr, rng, **{"glide": 0.3, "attack": 0.35, "release": 0.6,
                                               "vibrato": 0.08, "rate": 4.0, **shape})
    freq = freq * 2 ** (-0.35 * np.exp(-np.arange(n) / (0.16 * sr)))
    amps = [level ** (0.4 * k) * k ** -1.15 for k in range(1, 10)]
    tone = s.harmonics(freq, amps, n, sr)
    tone += 0.8 * s.resonate(tone, 640, 2.5, sr) + 0.12 * s.bandpass(s.noise(n, rng), 300, 2200, sr)
    return tone * level * 0.4


def ensemble(loop, player, notes, rng, at=0.0, gain=1.0, voices=3, width=0.7, room=0.5, lead=0.08, takes=0, **shape):
    """Several players on one line, slightly out of tune, spread from left to right.

    takes: for figures that repeat, how many different ones to play.
    """
    for v in range(voices):
        side = 0.0 if voices == 1 else 2 * v / (voices - 1) - 1
        tune = 2 ** (side * 0.055 / 12)
        part = [(a, b, f * tune, c) for a, b, f, c in notes]
        make = lambda: player(part, loop.sr, rng, **shape)
        line = loop.take((player, *part, *shape.items()), make, rng, takes) if takes else make()
        loop.add(line, at - lead / loop.beat, gain / voices ** 0.5, side * width, room)


# --- Struck and plucked -----------------------------------------------------------------

def tanpura(freq, sr, rng, seconds=7.0):
    """Drone string on a curved bridge: the overtones light up one after the other from the top down."""
    n = s.samples(seconds, sr)
    t = np.arange(n) / sr
    glow = np.log2(2.5 + 11 * np.exp(-t / 0.9))
    out = np.zeros(n)
    for k in range(1, 33):
        if k * freq > sr * 0.45:
            break
        amp = 0.5 / k + np.exp(-3.3 * (np.log2(k) - glow) ** 2) * (0.8 / k ** 0.35)
        fall = np.exp(t * (-6.0 * (1 + 0.035 * k) / seconds))
        out += amp * fall * np.sin(2 * np.pi * freq * k * (1 + 1.5e-5 * k * k) * t + rng.uniform(0, 6.283))
    return s.fade(s.normalize(out, 1.0), sr, 0.03, 0.8)


def drone(loop, sa, rng, notes=(-5, 0, 0, -12), every=1.0, start=0.0, stop=None, gain=0.2, room=0.35):
    """The tanpura's round of four strings, in semitones from sa."""
    strings = {semi: tanpura(sa * 2 ** (semi / 12), loop.sr, rng) for semi in dict.fromkeys(notes)}
    for i in range(int(round(((stop or loop.beats) - start) / every))):
        k = i % len(notes)
        loop.add(strings[notes[k]], start + i * every, gain * rng.uniform(0.85, 1), (-0.35, -0.1, 0.1, 0.35)[k % 4], room)


def lute(freq, sr, rng, seconds=2.5, bright=0.55, buzz=0.3):
    """Plucked string over a wooden body, with some of the sitar's buzz."""
    x = s.pluck(freq, seconds, sr, rng, decay=seconds * 1.1, bright=bright, position=0.13)
    x = s.formants(x, ((240, 2, 0.5), (900, 2.5, 0.35)), sr, 1.0)
    if buzz:
        x = x + buzz * s.highpass(np.abs(x) * x, 1200, sr) * 1.5
    return s.fade(s.normalize(x, 0.9), sr, 0.001, 0.2)


def strum(loop, player, notes, rng, at=0.0, gain=1.0, pan=0.0, room=0.3, **shape):
    """Plays (start, length, frequency, level) notes on a plucked instrument."""
    for start, _, freq, level in notes:
        x = loop.take((player, freq, *shape.items()), lambda: player(freq, loop.sr, rng, **shape), rng, 2)
        loop.add(x, at + start / loop.beat, gain * level * rng.uniform(0.85, 1),
                 pan + rng.uniform(-0.1, 0.1), room)


def tabla(sr, rng, freq):
    """The strokes as a dict: na (ringing rim), tin (soft), ge (bass, pressed up), ka (dry slap)."""
    out = {name: [] for name in ("na", "tin", "ge", "ka")}
    for _ in range(3):
        n = s.samples(0.7, sr)
        click = s.bandpass(s.noise(n, rng), 1500, 6000, sr) * s.ring(n, sr, 0.03, 0.0005)
        overtones = [freq * k * rng.uniform(0.997, 1.003) for k in (1, 2, 3, 4, 5.03)]
        out["na"].append(s.normalize(s.modal(overtones, (0.35, 0.9, 1, 0.4, 0.25), (0.3, 0.5, 0.45, 0.25, 0.18), n, sr) + 2 * click))
        out["tin"].append(s.normalize(s.modal(overtones, (1, 0.5, 0.2, 0.06, 0.03), (0.55, 0.4, 0.3, 0.2, 0.1), n, sr) + 0.5 * click))
        t = np.arange(n) / sr
        rise = freq * 0.27 * (1 + 0.4 * np.clip(t / 0.25, 0, 1) ** 1.5) * (1 + 0.5 * np.exp(-t / 0.012))
        bass = s.harmonics(rise, (1, 0.35, 0.12), n, sr) * s.ring(n, sr, 0.75)
        out["ge"].append(s.normalize(bass + 0.8 * s.lowpass(click, 2000, sr)))
        slap = s.bandpass(s.noise(n, rng), 500, 3500, sr) * s.ring(n, sr, 0.08, 0.0005)
        out["ka"].append(s.normalize(slap))
    return {name: [s.fade(x, sr, 0.0005, 0.05) for x in hits] for name, hits in out.items()}


def great_drum(sr, rng, freq=52, seconds=2.4, slap=0.12, tone=0.35):
    """Nagada: the big kettle drum of the army."""
    hits = []
    for _ in range(3):
        x = s.drum(freq * rng.uniform(0.98, 1.02), seconds, sr, rng, decay=seconds * 0.7, bend=0.55, tone=tone, slap=slap)
        hits.append(s.fade(s.normalize(s.soft_clip(x, 1.8)), sr, 0.0005, 0.3))
    return hits


def hand_drum(sr, rng, freq=110):
    hits = [s.drum(freq * rng.uniform(0.98, 1.02), 0.6, sr, rng, decay=0.4, bend=0.35, tone=0.6, slap=0.45) for _ in range(3)]
    return [s.fade(x, sr, 0.0005, 0.1) for x in hits]


def cymbal(sr, rng, freq=2300, seconds=1.4):
    """Manjira: a pair of small thick cymbals."""
    hits = []
    for _ in range(2):
        n = s.samples(seconds, sr)
        ratios = np.array([1, 1.006, 1.53, 2.01, 2.74, 3.37, 4.1]) * rng.uniform(0.998, 1.002, 7)
        x = s.modal(freq * ratios, (1, 0.8, 0.5, 0.6, 0.35, 0.25, 0.15), seconds / np.arange(1, 8) ** 0.5, n, sr, rng)
        hits.append(s.fade(s.normalize(x), sr, 0.001, 0.2))
    return hits


def rattle(sr, rng, low=4500, seconds=0.09):
    """Ankle bells or a seed shaker."""
    hits = []
    for _ in range(4):
        n = s.samples(seconds, sr)
        hits.append(s.normalize(s.highpass(s.noise(n, rng), low, sr) * s.envelope(n, sr, [(0, 0), (0.012, 1), (seconds, 0)]) ** 2))
    return hits


def temple_bell(freq, sr, rng, seconds=6.0, bright=0.4):
    return s.fade(s.bell(freq, seconds, sr, rng, decay=seconds, bright=bright), sr, 0.001, 1.0)
