"""Sound building blocks for Vanara Rising. Needs numpy 1.20 or newer, nothing else.

Audio is a float array, nominal range -1..1: mono (n,), stereo (n, 2).
`n` is a length in samples, `sr` the sample rate, `rng` a numpy Generator.
With wrap=True a function treats the array as a loop: what runs over the end
comes back in at the start, so the result joins end to start without a seam.
"""

import wave

import numpy as np


# --- Basics ---------------------------------------------------------------

def samples(seconds, sr):
    return int(round(seconds * sr))


def db(value):
    """Decibels to a gain factor."""
    return 10.0 ** (value / 20.0)


def loop_rate(freq, n, sr):
    """The nearest frequency that fits a whole number of cycles into n samples."""
    return max(1, round(freq * n / sr)) * sr / n


def rms(x):
    return float(np.sqrt(np.mean(np.square(x))))


def normalize(x, peak=0.9):
    top = np.max(np.abs(x))
    return x * (peak / top) if top > 0 else x


def place(out, x, start, gain=1.0, wrap=False):
    """Adds x into out, in place, from sample `start`. Without wrap the overhang is cut."""
    start = int(round(start))
    if wrap:
        start %= len(out)
        while len(x):
            part = x[:len(out) - start]
            out[start:start + len(part)] += part * gain
            x, start = x[len(part):], 0
        return out
    if start < 0:
        x, start = x[-start:], 0
    part = x[:max(0, len(out) - start)]
    out[start:start + len(part)] += part * gain
    return out


def write_wav(path, x, sr):
    """Writes 16-bit PCM."""
    x = np.asarray(x)
    if not np.all(np.isfinite(x)):
        raise ValueError(f"{path}: the sound holds NaN or infinity")
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1 if x.ndim == 1 else x.shape[1])
        out.setsampwidth(2)
        out.setframerate(int(sr))
        # Native byte order: wave turns it into the file's little-endian itself.
        out.writeframes(np.rint(np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())


# --- Oscillators ------------------------------------------------------------
# freq is a number or an array of n values, for glides and vibrato.

def cycles(freq, n, sr, phase=0.0):
    """Running phase in cycles, starting at `phase`."""
    if np.ndim(freq) == 0:
        return phase + np.arange(n) * (freq / sr)
    steps = np.asarray(freq, float) / sr
    return phase + np.cumsum(steps) - steps[0]


def sine(freq, n, sr, phase=0.0):
    return np.sin(2 * np.pi * cycles(freq, n, sr, phase))


def _blep(p, step):
    """Rounds the jump at the end of a cycle, which keeps aliasing down."""
    out = np.zeros_like(p)
    step = np.broadcast_to(step, p.shape)
    head = p < step
    t = p[head] / step[head]
    out[head] = t + t - t * t - 1
    tail = p > 1 - step
    t = (p[tail] - 1) / step[tail]
    out[tail] = t * t + t + t + 1
    return out


def saw(freq, n, sr, phase=0.0):
    p = cycles(freq, n, sr, phase) % 1.0
    return 2 * p - 1 - _blep(p, np.asarray(freq, float) / sr)


def square(freq, n, sr, phase=0.0, width=0.5):
    p = cycles(freq, n, sr, phase) % 1.0
    step = np.asarray(freq, float) / sr
    return np.where(p < width, 1.0, -1.0) + _blep(p, step) - _blep((p - width) % 1.0, step)


def triangle(freq, n, sr, phase=0.0):
    p = (cycles(freq, n, sr, phase) + 0.25) % 1.0
    return 1 - 4 * np.abs(p - 0.5)


def harmonics(freq, amps, n, sr, phase=0.0):
    """Sine partials at freq, 2 freq, 3 freq... An amp is a number or an array of n values."""
    base = 2 * np.pi * cycles(freq, n, sr, phase)
    top = np.max(freq)
    out = np.zeros(n)
    for k, amp in enumerate(amps, 1):
        if k * top >= sr * 0.48:
            break
        out += amp * np.sin(k * base)
    return out


# --- Noise and filters ------------------------------------------------------

def noise(n, rng, slope=0.0):
    """Noise at RMS 0.25. slope 0 is white, 1 pink, 2 brown. Always loops cleanly."""
    x = rng.standard_normal(n)
    if slope:
        spec = np.fft.rfft(x)
        # Flat below 1/2000 of the band, so brown noise does not turn into slow drift.
        f = np.maximum(np.linspace(0, 1, len(spec)), 1 / 2000)
        spec *= f ** (-slope / 2)
        spec[0] = 0
        x = np.fft.irfft(spec, n)
    return x * (0.25 / rms(x))


def fast_length(n):
    size = 1
    while size < n:
        size *= 2
    return min(size * part // 8 for part in (5, 6, 8) if size * part // 8 >= n) if size >= 8 else size


def _biquad(kind, cutoff, q, z):
    """Response of a two-pole filter at the points z (= e^-jw). cutoff in radians per sample."""
    w = np.clip(cutoff, 1e-5, np.pi * 0.98)
    cos, alpha = np.cos(w), np.sin(w) / (2 * q)
    if kind == "low":
        top = (1 - cos) / 2 * (1 + z) ** 2
    elif kind == "high":
        top = (1 + cos) / 2 * (1 - z) ** 2
    elif kind == "band":
        top = alpha * (1 - z * z)
    else:
        raise ValueError(f"unknown filter {kind!r}")
    return top / ((1 + alpha) - 2 * cos * z + (1 - alpha) * z * z)


def _filter(x, response, tail, wrap):
    """Multiplies the spectrum by response(z). tail is how long the filter rings, in samples."""
    n = len(x)
    size = n if wrap else fast_length(n + int(tail))
    z = np.exp(-2j * np.pi * np.arange(size // 2 + 1) / size)
    h = response(z)
    if x.ndim == 2:
        h = h[:, None]
    return np.fft.irfft(np.fft.rfft(x, size, axis=0) * h, size, axis=0)[:n]


def _butterworth(kind, x, cutoff, sr, order, wrap):
    if order % 2:
        raise ValueError("order must be even")
    qs = [1 / (2 * np.cos(np.pi * (2 * k + 1) / (2 * order))) for k in range(order // 2)]
    w = 2 * np.pi * cutoff / sr
    return _filter(x, lambda z: np.prod([_biquad(kind, w, q, z) for q in qs], axis=0),
                   6 * max(qs) * sr / cutoff, wrap)


def lowpass(x, cutoff, sr, order=2, wrap=False):
    return _butterworth("low", x, cutoff, sr, order, wrap)


def highpass(x, cutoff, sr, order=2, wrap=False):
    return _butterworth("high", x, cutoff, sr, order, wrap)


def bandpass(x, low, high, sr, order=2, wrap=False):
    return highpass(lowpass(x, high, sr, order, wrap), low, sr, order, wrap)


def resonate(x, freq, q, sr, wrap=False):
    """Two-pole resonance, gain 1 at freq: body, vowels, wind whistle."""
    w = 2 * np.pi * freq / sr
    return _filter(x, lambda z: _biquad("band", w, q, z), 6 * q * sr / freq, wrap)


def formants(x, peaks, sr, dry=0.0, wrap=False):
    """Several resonances side by side, as in a wooden body or a voice. peaks: (freq, q, gain)."""
    return _filter(x, lambda z: dry + sum(gain * _biquad("band", 2 * np.pi * freq / sr, q, z) for freq, q, gain in peaks),
                   max(6 * q * sr / freq for freq, q, _ in peaks), wrap)


def sweep(x, cutoff, sr, kind="low", q=0.707, wrap=False):
    """Filter with a moving cutoff. x is mono, cutoff an array of len(x), kind low, high or band."""
    size, hop = 1024, 512
    n = len(x)
    cutoff = np.broadcast_to(np.asarray(cutoff, float), (n,))
    window = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(size) / size)
    fft = size * 4
    z = np.exp(-2j * np.pi * np.arange(fft // 2 + 1) / fft)
    # In a loop the last frames may lie closer together, so the windows are summed and divided out.
    count = int(np.ceil(n / hop)) + (0 if wrap else 1)
    starts = np.round(np.arange(count) * (n / count if wrap else hop)).astype(int) - (0 if wrap else hop)
    out, total = np.zeros(n), np.zeros(n)
    for first in range(0, count, 256):
        at = starts[first:first + 256]
        index = at[:, None] + np.arange(size)
        if wrap:
            frames = x[index % n]
        else:
            frames = np.where((index >= 0) & (index < n), x[np.clip(index, 0, n - 1)], 0.0)
        middle = cutoff[(at + hop) % n if wrap else np.clip(at + hop, 0, n - 1)]
        h = _biquad(kind, (2 * np.pi * middle / sr)[:, None], q, z)
        done = np.fft.irfft(np.fft.rfft(frames * window, fft, axis=1) * h, fft, axis=1)
        for start, frame in zip(at, done):
            place(out, frame, start, wrap=wrap)
            place(total, window, start, wrap=wrap)
    return out / np.maximum(total, 1e-3)


# --- Envelopes ----------------------------------------------------------------

def envelope(n, sr, points):
    """Straight lines through (seconds, level) points."""
    at, level = zip(*points)
    return np.interp(np.arange(n) / sr, at, level)


def adsr(n, sr, attack, decay, sustain, release):
    """The release ends at the last sample."""
    t = np.arange(n) / sr
    out = np.interp(t, [0, attack, attack + decay], [0, 1, sustain])
    return out * np.clip((n / sr - t) / max(release, 1 / sr), 0, 1)


def ring(n, sr, seconds, attack=0.002):
    """A strike dying away: 60 dB down after `seconds`."""
    t = np.arange(n) / sr
    return 10 ** (-3 * t / seconds) * np.clip(t / max(attack, 1e-6), 0, 1)


def fade(x, sr, fade_in=0.003, fade_out=0.01):
    """Rounded fades at both ends, so a one-shot starts and stops at zero."""
    out = np.array(x, float)
    for seconds, end in ((fade_in, False), (fade_out, True)):
        k = min(samples(seconds, sr), len(out))
        ramp = 0.5 - 0.5 * np.cos(np.pi * np.arange(k) / max(k, 1))
        if out.ndim == 2:
            ramp = ramp[:, None]
        if end:
            out[len(out) - k:] *= ramp[::-1]
        else:
            out[:k] *= ramp
    return out


# --- Instruments ----------------------------------------------------------------

def pluck(freq, seconds, sr, rng, decay=3.0, bright=0.5, position=0.2):
    """Karplus-Strong string. decay: seconds to fall 60 dB. position: where it is plucked, 0..0.5."""
    n = samples(seconds, sr)
    period = sr / freq
    delay = int(period) - 2
    if delay < 6:
        raise ValueError("pluck: freq is too high for this sample rate")
    # Loop filter: a short symmetric lowpass, then a 4-point fraction of a sample for exact pitch.
    d = period - 1 - delay
    fraction = [np.prod([(d - m) / (k - m) for m in range(4) if m != k]) for k in range(4)]
    b = 0.25 * (1 - np.clip(bright, 0, 1)) ** 2 + 0.002
    taps = np.convolve([b, 1 - 2 * b, b], fraction)
    # The fundamental loses exactly its share per round, unless that would let 0 Hz grow.
    loss = 10 ** (-3 / (freq * decay))
    taps *= min(loss / abs(np.sum(taps * np.exp(-2j * np.pi / period * np.arange(6)))), 0.99999)

    size = int(round(period))
    burst = rng.uniform(-1, 1, size)
    burst = lowpass(burst, sr * (0.06 + 0.38 * bright), sr, wrap=True)
    burst = burst - np.roll(burst, max(1, int(position * size)))
    burst -= burst.mean()

    lead = delay + len(taps)
    y = np.zeros(lead + n)
    y[lead:lead + size] = burst[:n]
    for start in range(lead, lead + n, delay):
        stop = min(start + delay, lead + n)
        y[start:stop] += np.convolve(y[start - delay - len(taps) + 1:stop - delay], taps, "valid")
    return normalize(y[lead:], 1.0)


def modal(freqs, amps, decays, n, sr, rng=None):
    """Sum of dying sines: anything struck. decays: seconds to fall 60 dB. rng gives random phases."""
    out = np.zeros(n)
    t = np.arange(n) / sr
    for freq, amp, decay in zip(freqs, amps, decays):
        if freq < sr * 0.48:
            start = rng.uniform(0, 2 * np.pi) if rng is not None else 0.0
            heard = t[:samples(1.6 * decay, sr)]  # 96 dB down after that
            out[:len(heard)] += amp * np.exp(-6.9078 / decay * heard) * np.sin(2 * np.pi * freq * heard + start)
    return out


BELL = ((0.5, 0.35, 1.0), (1.0, 1.0, 0.8), (1.19, 0.45, 0.6), (1.5, 0.25, 0.5), (2.0, 0.7, 0.45),
        (2.52, 0.3, 0.3), (3.01, 0.28, 0.24), (4.17, 0.2, 0.16), (5.43, 0.13, 0.1), (6.8, 0.08, 0.07))


def bell(freq, seconds, sr, rng, decay=4.0, bright=0.5):
    """Cast bell. Each partial is a pair a hair apart, which makes it shimmer."""
    n = samples(seconds, sr)
    freqs, amps, decays = [], [], []
    for ratio, amp, length in BELL:
        amp *= (0.4 + 1.2 * bright) ** np.log2(max(ratio, 1))
        split = rng.uniform(0.0004, 0.0012)
        freqs += [freq * ratio * (1 - split), freq * ratio * (1 + split)]
        amps += [amp * 0.6, amp * 0.4]
        decays += [decay * length] * 2
    out = modal(freqs, amps, decays, n, sr) * np.clip(np.arange(n) / (0.001 * sr), 0, 1)
    return normalize(out, 1.0)


MEMBRANE = ((1.0, 1.0, 1.0), (1.594, 0.55, 0.6), (2.136, 0.35, 0.45), (2.296, 0.3, 0.4),
            (2.653, 0.2, 0.32), (2.918, 0.16, 0.28), (3.156, 0.12, 0.24), (3.5, 0.1, 0.2))


def drum(freq, seconds, sr, rng, decay=0.8, bend=0.3, tone=0.5, slap=0.3):
    """Skin drum. bend: how far above freq the pitch starts. tone: overtones. slap: stick noise."""
    n = samples(seconds, sr)
    t = np.arange(n) / sr
    angle = 2 * np.pi * cycles(freq * (1 + bend * np.exp(-t / 0.035)), n, sr)
    out = np.zeros(n)
    for ratio, amp, length in MEMBRANE:
        if freq * ratio * (1 + bend) < sr * 0.48:
            amp *= 1 if ratio == 1 else 2 * tone
            out += amp * 10 ** (-3 * t / (decay * length)) * np.sin(angle * ratio)
    hit = bandpass(noise(n, rng), min(8 * freq, sr * 0.1), min(40 * freq, sr * 0.4), sr)
    out += slap * 6 * hit * 10 ** (-3 * t / 0.06)
    return normalize(out * np.clip(t / 0.0015, 0, 1), 1.0)


# --- Space and level ----------------------------------------------------------------

def pan(x, position):
    """Mono to stereo at equal power. position: -1 left, 0 middle, 1 right, number or array."""
    angle = (np.asarray(position, float) + 1) * np.pi / 4
    return np.stack([x * np.cos(angle), x * np.sin(angle)], axis=1)


def reverb(x, sr, rng, seconds=1.5, mix=0.25, damping=0.5, predelay=0.012, wrap=False):
    """Room made of dying noise; high tones die first, more so with damping.

    Keeps the number of channels; stereo gets a different room left and right.
    Without wrap the result is longer than x by `seconds` + `predelay`.
    """
    n = samples(seconds, sr)
    t = np.arange(n) / sr
    edges = [60, 250, 1000, 4000, sr * 0.45]
    rooms = []
    for _ in range(1 if x.ndim == 1 else x.shape[1]):
        room = np.zeros(n)
        for band in range(4):
            length = seconds * (1 - 0.85 * damping * band / 3)
            room += bandpass(noise(n, rng), edges[band], edges[band + 1], sr) * 10 ** (-3 * t / length)
        room = np.concatenate([np.zeros(samples(predelay, sr)), room * np.clip(t / 0.004, 0, 1)])
        rooms.append(room / np.sqrt(np.sum(room ** 2)))
    room = rooms[0] if x.ndim == 1 else np.stack(rooms, axis=1)
    full = len(x) + len(room)
    size = fast_length(full)
    wet = np.fft.irfft(np.fft.rfft(x, size, axis=0) * np.fft.rfft(room, size, axis=0), size, axis=0)[:full]
    out = np.zeros((len(x) if wrap else full,) + x.shape[1:])
    place(out, x, 0, 1 - mix)
    return place(out, wet, 0, mix, wrap=wrap)


def soft_clip(x, drive=1.0):
    """Warm saturation. The result stays inside -1..1."""
    return np.tanh(x * drive)


def limit(x, ceiling, sr, seconds=0.03, wrap=False):
    """Turns the gain down smoothly around peaks, so nothing passes the ceiling."""
    level = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    if len(x) == 0 or level.max() <= ceiling:
        return x
    half = max(1, samples(seconds, sr) // 2)
    gain = np.pad(ceiling / np.maximum(level, ceiling), 2 * half, mode="wrap" if wrap else "edge")
    window = np.lib.stride_tricks.sliding_window_view(gain, 2 * half + 1)
    lowest = np.concatenate([window[i:i + 65536].min(axis=1) for i in range(0, len(window), 65536)])
    shape = np.hanning(2 * half + 3)[1:-1]
    size = fast_length(len(lowest) + len(shape))
    gain = np.fft.irfft(np.fft.rfft(lowest, size) * np.fft.rfft(shape / shape.sum(), size), size)
    gain = np.minimum(gain[2 * half:2 * half + len(x)], 1.0)
    return x * (gain if x.ndim == 1 else gain[:, None])


def loudness(x, sr):
    """Loudness in LUFS (ITU-R BS.1770: weighted for the ear, silent parts left out)."""
    def ear(z):
        k, high, q = np.tan(np.pi * 1681.97 / sr), db(3.99984), 0.70718
        middle = high ** 0.49967
        top = (high + middle * k / q + k * k) + 2 * (k * k - high) * z + (high - middle * k / q + k * k) * z * z
        low = (1 + k / q + k * k) + 2 * (k * k - 1) * z + (1 - k / q + k * k) * z * z
        return top / low * _biquad("high", 2 * np.pi * 38.135 / sr, 0.50033, z)

    y = _filter(x, ear, sr * 0.2, False)
    power = y ** 2 if y.ndim == 1 else np.sum(y ** 2, axis=1)
    block, hop = min(len(power), samples(0.4, sr)), samples(0.1, sr)
    total = np.concatenate([[0], np.cumsum(power)])
    starts = np.arange(0, len(power) - block + 1, hop)
    blocks = (total[starts + block] - total[starts]) / block
    blocks = blocks[blocks > 10 ** ((-70 + 0.691) / 10)]
    if len(blocks) == 0:
        return -np.inf
    blocks = blocks[blocks > blocks.mean() * 0.1]
    return float(-0.691 + 10 * np.log10(blocks.mean()))
