"""Renders the music and ambience loops: python build.py <output folder> [id or kind/id ...]

Writes <output folder>/music/<id>.wav and <output folder>/ambience/<id>.wav, 32 kHz stereo.
The seed comes from the name, so every run gives the same sound. Needs Python 3 and
numpy 1.20 or newer.
"""

import sys
import time
import zlib
from pathlib import Path

# Before the imports, so that it also works without numpy.
if __name__ == "__main__" and {"-h", "--help"} & set(sys.argv[1:]):
    print(__doc__)
    sys.exit()

try:
    import numpy as np
    found = tuple(int(part) for part in np.__version__.split(".")[:2])
except ModuleNotFoundError:
    found = (0, 0)
if found < (1, 20):
    sys.exit(f'build.py needs numpy 1.20 or newer. Install it with: "{sys.executable}" -m pip install --upgrade numpy')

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
    if not arguments or arguments[0].startswith("-"):
        sys.exit(__doc__)
    folder, wanted = Path(arguments[0]), set(arguments[1:])
    jobs = [(kind, name) for kind, pieces in KINDS.items() for name in pieces
            if not wanted or name in wanted or f"{kind}/{name}" in wanted]
    unknown = wanted - {name for _, name in jobs} - {f"{kind}/{name}" for kind, name in jobs}
    if unknown:
        sys.exit(f"unknown: {', '.join(sorted(unknown))}")
    for kind in KINDS:
        (folder / kind).mkdir(parents=True, exist_ok=True)
    # One after the other: a piece holds several hundred MB while it is made.
    for kind, name in jobs:
        print(render(kind, name, folder), flush=True)


if __name__ == "__main__":
    main(sys.argv[1:])
