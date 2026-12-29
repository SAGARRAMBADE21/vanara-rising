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


def check_wav(path, kind):
    with wave.open(str(path), "rb") as wav:
        sr, channels = wav.getframerate(), wav.getnchannels()
        frames = wav.getnframes()
        if wav.getsampwidth() != 2:
            raise ValueError("expected 16-bit PCM")
        if kind == "sfx":
            if sr != 44100 or channels != 1:
                raise ValueError("expected 44.1 kHz mono")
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
    if kind in LOOPS:
        if seam_click(samples, sr):
            raise ValueError("possible click at loop seam")
        blocks = samples[:frames // sr * sr].reshape(-1, sr, channels)
        if np.any(blocks.std(axis=1) < 3):
            raise ValueError("silent second in loop")
    elif np.any(samples.std(axis=0) < 3):
        raise ValueError("silent or constant channel")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, nargs="?", default=GAME_AUDIO)
    folder = parser.parse_args().folder.resolve()
    count = faults = size = 0
    for kind in ("sfx", *LOOPS):
        for path in sorted((folder / kind).glob("*")):
            if path.suffix.lower() not in (".wav", ".ogg"):
                continue
            try:
                if kind == "sfx" or path.suffix.lower() == ".ogg" or folder == GAME_AUDIO:
                    size += path.stat().st_size
                if path.suffix.lower() == ".wav":
                    check_wav(path, kind)
                    count += 1
            except (OSError, ValueError, EOFError, wave.Error) as exc:
                print(f"FAIL {path}: {exc or 'invalid WAV'}")
                faults += 1
    if size >= MAX_BYTES:
        print(f"FAIL game audio must be under {MAX_BYTES} bytes")
        faults += 1
    if not count and not faults:
        print(f"FAIL no WAVs under {folder} in sfx/, ambience/ or music/")
        faults += 1
    print(f"{count} WAVs passed, {faults} faults, {size} game audio bytes")
    return int(bool(faults))


if __name__ == "__main__":
    raise SystemExit(main())
