"""Renders the music and ambience loops: python build.py <output folder> [id or kind/id ...]

Writes <output folder>/music/<id>.wav and <output folder>/ambience/<id>.wav, 32 kHz stereo.
The seed comes from the name, so every run gives the same sound. Needs Python 3 and numpy.
"""

import os
import sys
import time
import zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

# The pieces run side by side, so each one keeps to a single thread. Set before numpy loads.
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")

import numpy as np

import ambience
import music
import synth as s

RATE = 32000
CEILING = s.db(-2)  # room for what the Ogg encoder adds to the peaks
KINDS = {"music": music.PIECES, "ambience": ambience.PIECES}


def render(kind, name, folder):
    began = time.time()
    piece, target = KINDS[kind][name]
    x = piece(RATE, np.random.default_rng(zlib.crc32(f"{kind}/{name}".encode())))
    # The limiter takes a little loudness away, so level twice.
    for _ in range(2):
        x = s.limit(x * s.db(target - s.loudness(x, RATE)), CEILING, RATE, wrap=True)
    s.write_wav(Path(folder) / kind / f"{name}.wav", x, RATE)
    return f"{kind}/{name}: {len(x) / RATE:.1f} s, {s.loudness(x, RATE):.1f} LUFS, took {time.time() - began:.0f} s"


def main(arguments):
    if not arguments:
        sys.exit(__doc__)
    folder, wanted = Path(arguments[0]), set(arguments[1:])
    jobs = [(kind, name) for kind, pieces in KINDS.items() for name in pieces
            if not wanted or name in wanted or f"{kind}/{name}" in wanted]
    unknown = wanted - {name for _, name in jobs} - {f"{kind}/{name}" for kind, name in jobs}
    if unknown:
        sys.exit(f"unknown: {', '.join(sorted(unknown))}")
    for kind in KINDS:
        (folder / kind).mkdir(parents=True, exist_ok=True)
    # Four at most: each one holds several hundred MB while it is made.
    with ProcessPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
        for line in pool.map(render, *zip(*jobs), [folder] * len(jobs)):
            print(line, flush=True)


if __name__ == "__main__":
    main(sys.argv[1:])
