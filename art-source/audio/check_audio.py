"""Check PCM WAVs in sfx/, ambience/ and music/ under a given audio folder.

External loop WAVs are intermediates. Only the game assets count towards the
60 MB budget. Ogg files count towards size but aren't decoded here.
"""
import argparse
from pathlib import Path
import wave

import numpy as np


GAME_AUDIO = Path(__file__).resolve().parents[2] / "game/audio"
LOOPS = {"ambience": (20, 30), "music": (60, 90)}
MAX_BYTES = 60_000_000
VARIANTS = """step_grass step_rock step_water step_snow step_wood swing_light swing_heavy
hit_flesh hit_armor block parry gada_slam leap_charge leap land_soft land_hard dodge
ember_burst raider_shout brute_roar wolf_growl wolf_bite watcher_hum arrow conch bell
fire_crackle thunder boulder"""
EXPECTED = {
    "sfx": {f"{name}_{i}" for name in VARIANTS.split() for i in (1, 2, 3)}
           | {"ui_move_1", "ui_accept_1", "ui_back_1", "pickup_1", "heal_1"},
    "ambience": set("river waterfall forest night_city rain snow_wind cave ocean storm high_wind".split()),
    "music": set("dawn forest night_city duel muster cave ashoka battle flight title".split()),
}


def seam_click(samples, sr):
    # A continuous wave needn't start at zero. Compare both step and curvature
    # across the join with their local RMS on either side, per channel.
    n = sr // 40
    edges = np.concatenate((samples[-n:], samples[:n])).astype(np.float32)
    for order in (1, 2):
        diff = np.diff(edges, n=order, axis=0)
        nearby = np.concatenate((diff[:n - 4], diff[n + 2:]))
        rms = np.sqrt(np.mean(nearby**2, axis=0))
        if np.any(np.abs(diff[n - order:n]) > np.maximum(40, 5 * rms)):
            return True
    return False


def check_ambience_level(samples, sr):
    # A one-sided fade can leave a large jump without a sample discontinuity.
    # Music may instead start on a strong downbeat.
    n = sr // 25  # 40 ms
    before = samples[-n:].std(axis=0)
    after = samples[:n].std(axis=0)
    if np.any(np.maximum(before, after) > 10 ** (12 / 20) * np.minimum(before, after)):
        raise ValueError("ambience level changes by over 12 dB at loop seam")


def check_join(samples, sr):
    if seam_click(samples, sr):
        raise ValueError("possible click at loop seam")

    # Measure outwards from the join. A fade to zero on BOTH sides looks
    # different from a note starting on the downbeat or a sustained rest.
    edges = np.stack((samples[-sr:][::-1], samples[:sr])).astype(np.float32)
    for ms in (5, 25, 80):
        n = ms * sr // 1000
        inner = edges[:, :n].std(axis=1)
        shoulder = edges[:, 2*n:4*n].std(axis=1)
        outer = edges[:, 5*n:10*n].std(axis=1)
        dip = (inner < .18 * outer) & (inner < .4 * shoulder) & (outer > 32)
        if np.any(dip.all(axis=0)):
            raise ValueError("level dips at loop seam")

    # A gain step affects both the full signal and its first differences.
    # A pluck on the downbeat may change just the treble by 15 dB or more.
    bands = np.diff(edges[:, :sr // 5 + 1], axis=1).reshape(2, 8, -1, samples.shape[1])
    levels = bands.std(axis=2)
    steady = levels.max(axis=1) < 2 * levels.min(axis=1)
    highs = np.median(levels, axis=1)
    full = edges[:, :sr // 5].std(axis=1)
    ratio = highs[1] / np.maximum(highs[0], 1)
    gain = full[1] / np.maximum(full[0], 1)
    jump = ((ratio > 3) & (gain > 3)) | ((ratio < 1/3) & (gain < 1/3))
    if np.any(jump & steady.all(axis=0)):
        raise ValueError("level jumps at loop seam")


def check_gaps(samples, sr, kind):
    # Find every run of near-zero samples, including runs across the join.
    # Music may rest, but a hard cut into or out of that rest is a fault.
    for channel in samples.T:
        quiet = np.abs(channel) <= 3
        edges = np.flatnonzero(quiet != np.roll(quiet, 1))
        if not len(edges):
            continue
        if not quiet[edges[0]]:
            edges = np.roll(edges, -1)
        starts, ends = edges[::2], edges[1::2]
        gaps = (ends - starts) % len(channel) >= sr // 4
        if kind == "ambience" and gaps.any():
            raise ValueError("silent gap in ambience")
        # Allow the first few samples of a steep but continuous attack.
        for sides, direction in ((starts[gaps] - 1, -1), (ends[gaps], 1)):
            for i in sides:
                nearby = channel[(i + direction * np.arange(32)) % len(channel)]
                slope = np.diff(nearby.astype(float))
                if abs(channel[i]) > max(128, 5 * np.sqrt(np.mean(slope**2))):
                    raise ValueError("abrupt cut to or from silence in music")


def check_wav(path, kind):
    with wave.open(str(path), "rb") as wav:
        sr, channels = wav.getframerate(), wav.getnchannels()
        frames = wav.getnframes()
        if wav.getsampwidth() != 2:
            raise ValueError("expected 16-bit PCM")
        if kind == "sfx":
            if sr != 44100 or channels != 1:
                raise ValueError("expected 44.1 kHz mono")
            if frames > 10 * sr:
                raise ValueError("effect longer than 10 s")
        else:
            if sr != 32000 or channels not in (1, 2):
                raise ValueError("expected 32 kHz mono or stereo")
            low, high = LOOPS[kind]
            if not low * sr <= frames <= high * sr:
                raise ValueError(f"{frames / sr:.5f} s outside {low}–{high} s")
        raw = wav.readframes(frames)
    if not frames or len(raw) != frames * 2 * channels:
        raise ValueError("empty or truncated WAV")
    samples = np.frombuffer(raw, dtype="<i2").reshape(-1, channels)
    if samples.min() <= -32767 or samples.max() == 32767:
        raise ValueError("clipping at full scale")
    if any(channel.std() < 32 for channel in samples.T):
        raise ValueError("silent or constant channel (below -60 dBFS)")
    if kind in LOOPS:
        check_join(samples, sr)
        if kind == "ambience":
            check_ambience_level(samples, sr)
        check_gaps(samples, sr, kind)
    else:
        if np.abs(samples[:sr // 4]).max() < 32:
            raise ValueError("effect starts with silence")
        if np.abs(samples[[0, -1]]).max() > 32:
            raise ValueError("abrupt effect start or end")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, nargs="?", default=GAME_AUDIO)
    folder = parser.parse_args().folder.resolve()
    count = faults = size = skipped = 0
    for kind, expected in EXPECTED.items():
        subdir = folder / kind
        if not subdir.exists():
            print(f"{kind}/ not checked (absent)")
            continue
        found = set()
        for path in sorted(subdir.glob("*")):
            if path.suffix.lower() not in (".wav", ".ogg"):
                continue
            try:
                length = path.stat().st_size
                if kind == "sfx" or path.suffix.lower() == ".ogg" or folder == GAME_AUDIO:
                    size += length
                if path.stem not in expected or path.suffix not in (".wav", ".ogg"):
                    raise ValueError("unknown filename")
                found.add(path.stem)
                if not length or not path.is_file():
                    raise ValueError("empty or invalid file")
                if path.suffix == ".ogg":
                    print(f"{path} not checked (no Ogg decoder)")
                    skipped += 1
                    if kind == "sfx":
                        raise ValueError("effects require WAV")
                else:
                    check_wav(path, kind)
                    count += 1
            except (OSError, ValueError, EOFError, wave.Error) as exc:
                print(f"FAIL {path}: {exc or 'invalid WAV'}")
                faults += 1
        missing = expected - found
        if missing:
            print(f"FAIL {kind}/ missing: {', '.join(sorted(missing))}")
            faults += len(missing)
    if size >= MAX_BYTES:
        print(f"FAIL game audio must be under {MAX_BYTES} bytes")
        faults += 1
    if not count and not skipped and not faults:
        print(f"FAIL no audio under {folder} in sfx/, ambience/ or music/")
        faults += 1
    print(f"{count} WAVs passed, {faults} faults, {size} game audio bytes")
    return int(bool(faults))


if __name__ == "__main__":
    raise SystemExit(main())
