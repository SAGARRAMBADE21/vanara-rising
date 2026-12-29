"""The music of Vanara Rising: one function per loop, every phrase written for this game.

Phrases are (step of the raga, beats, loudness) and None for a rest. Step 0 is sa.
"""

import numpy as np

import synth as s
from instruments import (Loop, bowed, conch, cymbal, drone, ensemble, flute, great_drum, hand_drum, hz, lute,
                         phrase, rattle, singer, strum, tabla, temple_bell)

BHAIRAV = (0, 1, 4, 5, 7, 8, 11)
DURGA = (0, 2, 5, 7, 9)
KHAMAJ = (0, 2, 4, 5, 7, 9, 10)
CHANDRAKAUNS = (0, 3, 5, 8, 11)
MALKAUNS = (0, 3, 5, 8, 10)
SHIVARANJANI = (0, 2, 3, 7, 9)
KIRWANI = (0, 2, 3, 5, 7, 8, 11)
YAMAN = (0, 2, 4, 6, 7, 9, 11)
CHARUKESHI = (0, 2, 4, 5, 7, 8, 10)

# The theme of the game, 16 beats. Title, muster and flight each bend it to their own raga.
THEME = [(0, 3), (4, 1), (5, 2), (4, 1), (2, 1), (3, 3), (1, 1), (0, 4)]
ANSWER = [(4, 3), (5, 1), (7, 3), (6, 1), (4, 2), (2, 1), (3, 1), (1, 4)]


def chord(sa, raga, steps, seconds, level=1.0):
    """One held note per step, each as its own line."""
    return [[(0.0, seconds, hz(sa, raga, step), level)] for step in steps]


def pads(loop, player, sa, raga, changes, rng, start=0.0, gain=0.1, voices=2, **shape):
    """changes: (steps, beats) in a row."""
    at = start
    for steps, beats in changes:
        for i, note in enumerate(chord(sa, raga, steps, beats * loop.beat)):
            ensemble(loop, player, note, rng, at, gain, voices, 0.4 + 0.15 * i, 0.6,
                     **{"attack": 0.9, "release": 1.2, "lead": 0.45, "takes": 1, **shape})
        at += beats


def dawn(sr, rng):
    loop, sa = Loop(sr, 76, 60), 146.83
    drone(loop, sa, rng, every=1.0, gain=0.17)
    say = lambda steps, at, gain=0.2: ensemble(loop, flute, phrase(sa * 2, BHAIRAV, steps, loop.beat), rng, at, gain,
                                               1, 0, 0.7, glide=0.16, vibrato=0.18)
    say([(0, 3, .6), (1, 1, .6), (2, 4, .8), (1, 1.5, .7), (0, 3.5, .6)], 5)
    say([(2, 1.5, .7), (3, 1, .7), (4, 4.5, .9), (5, 1, .8), (4, 1.5, .8), (3, 1, .7), (2, 4, .7)], 21)
    say([(4, 1, .7), (6, 1, .8), (7, 4.5, 1), (8, 1.5, .9), (7, 2, .9), (5, 1, .8), (4, 4, .7)], 38)
    say([(5, 1.5, .8), (4, 1, .7), (3, 1, .7), (2, 3, .7), (1, 2, .6), (0, 5, .6)], 56)
    for at, step in ((0, 7), (17, 4), (19, 7), (35, 9), (53, 7), (54.5, 4), (70, 2)):
        loop.add(temple_bell(hz(sa * 2, BHAIRAV, step), sr, rng), at, 0.075, rng.uniform(-0.6, 0.6), 0.9)
    pads(loop, bowed, sa / 2, BHAIRAV, [((0, 4), 19), ((0, 5), 18), ((0, 4), 20), ((0, 2), 19)], rng, gain=0.07,
         bright=0.05, attack=2.5, release=2.5)
    return loop.mix(rng, 3.5, 0.6)


def forest(sr, rng):
    loop, sa = Loop(sr, 96, 84), 174.61
    arpeggios = ([0, 3, 5, 7, 5, 3], [0, 2, 5, 7, 5, 2], [1, 3, 6, 8, 6, 3], [0, 3, 5, 8, 7, 5])
    for bar in range(32):
        steps = arpeggios[(bar // 2) % 4]
        gain = 0.17 if bar % 16 < 12 else 0.11
        notes = phrase(sa, DURGA, [(step, 0.5, 1 if i == 0 else 0.65) for i, step in enumerate(steps)], loop.beat)
        strum(loop, lute, notes, rng, bar * 3, gain, -0.3, 0.4, bright=0.35, buzz=0.0, seconds=1.8)
    say = lambda steps, at, gain=0.2: ensemble(loop, flute, phrase(sa * 2, DURGA, steps, loop.beat), rng, at, gain, 1, 0, 0.7)
    say([(3, 1.5, .8), (4, .5, .7), (5, 3, .9), (4, .5, .7), (3, .5, .7), (2, 3, .7)], 6)
    say([(2, 1, .7), (3, .5, .7), (4, 1.5, .9), (3, 1, .8), (1, 1, .7), (0, 3.5, .7)], 18)
    say([(5, 1.5, .9), (6, .5, .8), (7, 2.5, 1), (6, .5, .8), (5, 1, .8), (4, .5, .7), (3, 3, .8)], 36)
    say([(4, 1, .8), (3, .5, .7), (2, 1.5, .8), (1, 1, .7), (2, 1, .7), (0, 4, .7)], 51)
    say([(7, .5, .7), (5, .5, .7), (7, 2, .8)], 72, 0.15)
    say([(3, .5, .7), (2, .5, .7), (3, 2.5, .8), (1, .5, .6), (0, 3, .6)], 80, 0.18)
    pads(loop, bowed, sa, DURGA, [((0, 3), 12), ((-1, 2), 12), ((1, 3), 12), ((0, 3), 12)] * 2, rng, gain=0.05, bright=0.15)
    loop.rhythm(rattle(sr, rng), "3.2.5.2.4.2.", rng, 12, 84, gain=0.045, pan=0.45, room=0.3)
    loop.rhythm(hand_drum(sr, rng, 98), "6.....3...4.", rng, 24, 72, gain=0.13, pan=0.15, room=0.5)
    return loop.mix(rng, 2.6, 0.55)


def night_city(sr, rng):
    loop, sa = Loop(sr, 128, 104), 138.59
    drone(loop, sa, rng, every=1.0, gain=0.09)
    first = [(4, .5), (5, .5), (6, .5), (5, .5), (4, 1), (2, .5), (3, .5), (4, 1.5), (3, .5), (2, .5), (1, .5), (2, 1)]
    second = [(2, .5), (3, .5), (4, .5), (2, .5), (3, 1), (1, .5), (2, .5), (0, 1.5), (1, .5), (0, .5), (-1, .5), (0, 1)]
    high = [(7, 1), (8, .5), (7, .5), (6, .5), (5, .5), (6, 1), (5, .5), (4, .5), (5, .5), (6, .5), (4, 2)]
    fall = [(9, .5), (8, .5), (7, .5), (6, .5), (7, .5), (5, .5), (4, .5), (3, .5), (4, .5), (2, .5), (3, .5), (1, .5), (0, 2)]
    tune = [first, second, first, fall, None, high, high, fall, first, second, high, fall, None, first, second, None]
    for i, steps in enumerate(tune):
        if steps:
            notes = phrase(sa * 2, KHAMAJ, steps, loop.beat)
            strum(loop, lute, notes, rng, i * 8, 0.24, -0.15, 0.3, bright=0.65, buzz=0.45, seconds=2.0)
            if i in (5, 6, 7, 10, 11):
                ensemble(loop, flute, phrase(sa * 4, KHAMAJ, steps, loop.beat), rng, i * 8, 0.065, 1, 0, 0.5, glide=0.05, attack=0.05)
    for bar, step in enumerate([0, 0, 3, 0, 0, 4, 3, 0] * 4):
        for beat, up in ((0, 0), (1.5, 4), (2.5, 2), (3, 4)):
            strum(loop, lute, [(0, 0, hz(sa, KHAMAJ, step + up), 1 if beat == 0 else 0.6)], rng, bar * 4 + beat, 0.13, 0.4,
                  0.3, bright=0.3, buzz=0.1, seconds=1.4)
    drums = tabla(sr, rng, 277.18)
    for start, stop in ((8, 96), (104, 128)):
        loop.rhythm(drums["na"], "8..36.5.8..46.7.", rng, start, stop, gain=0.2, pan=0.2, room=0.2)
        loop.rhythm(drums["ge"], "9.....6...7.....", rng, start, stop, gain=0.34, pan=0.05, room=0.15)
    loop.rhythm(drums["tin"], "..5...4...5..3.4", rng, 32, 96, gain=0.14, pan=0.25, room=0.2)
    loop.rhythm(drums["ka"], "......3....3..4.", rng, 32, 128, gain=0.11, pan=0.2, room=0.2)
    loop.rhythm(cymbal(sr, rng), "..7...7.", rng, 16, 128, gain=0.035, pan=-0.5, room=0.5)
    loop.rhythm(rattle(sr, rng), "5.3.6.3.", rng, 40, 96, gain=0.05, pan=0.55, room=0.3)
    return loop.mix(rng, 1.8, 0.5)


def duel(sr, rng):
    loop, sa = Loop(sr, 176, 150), 73.42
    low, deep = great_drum(sr, rng, 62, 1.0, 0.25), great_drum(sr, rng, 46, 2.0, 0.12)
    skins = hand_drum(sr, rng, 120)
    loop.rhythm(low, "9..5..7.9.5.7.5.", rng, 0, 176, gain=0.42, pan=-0.1, room=0.25)
    loop.rhythm(deep, "9...............9.........7.....", rng, 0, 176, gain=0.5, room=0.4)
    loop.rhythm(skins, "3.535.353.535.75", rng, 16, 80, gain=0.2, pan=0.35, room=0.25)
    loop.rhythm(skins, "3575357535753577", rng, 96, 176, gain=0.21, pan=0.35, room=0.25)
    loop.rhythm(hand_drum(sr, rng, 175), "....7..5....7.57", rng, 32, 176, gain=0.16, pan=-0.45, room=0.3)
    # A bowed figure that never rests, one more voice each time round.
    figure = [(0, .5, 1), (0, .5, .6), (1, .5, .8), (0, .5, .6), (2, .5, .9), (1, .5, .6), (0, .5, .8), (-1, .5, .7)]
    turn = [(0, .5, 1), (0, .5, .6), (3, .5, .9), (2, .5, .7), (3, .5, .9), (4, .5, .8), (2, .5, .8), (1, .5, .7)]
    for i, steps in enumerate([figure, figure, figure, turn] * 11):
        if i not in (20, 21, 22, 23):
            ensemble(loop, bowed, phrase(sa, CHANDRAKAUNS, steps, loop.beat), rng, i * 4, 0.19, 2, 0.4, 0.2, 0.02,
                     takes=2, attack=0.03, release=0.06, glide=0.02, vibrato=0.0, bright=0.5)
    cry = [(5, 3, 1), (6, 1, .8), (5, 2, .9), (4, 2, .8), (3, 4, .9), (2, 1, .7), (3, 3, .8)]
    reply = [(7, 3, 1), (6, 1, .9), (5, 2, .9), (4, 1, .8), (3, 1, .8), (5, 5, 1), (None, 3)]
    for at, steps in ((32, cry), (48, reply), (96, cry), (112, reply), (128, cry), (144, reply)):
        ensemble(loop, bowed, phrase(sa * 2, CHANDRAKAUNS, steps, loop.beat), rng, at, 0.27, 3, 0.7, 0.5, bright=0.7)
        if at >= 128:
            ensemble(loop, singer, phrase(sa * 2, CHANDRAKAUNS, steps, loop.beat), rng, at, 0.22, 3, 0.8, 0.6, attack=0.2)
    pads(loop, singer, sa, CHANDRAKAUNS, [((0, 2), 8), ((0, 3), 8)], rng, 80, 0.2, 3)
    return loop.mix(rng, 1.6, 0.55)


def muster(sr, rng):
    loop, sa = Loop(sr, 104, 88), 130.81
    for at, steps in ((0, [(0, 6, .9)]), (8, [(0, 2.5, .8), (4, 5, 1)]), (72, [(4, 7, 1)])):
        ensemble(loop, conch, phrase(sa * 1.5 if at == 72 else sa * 2, KHAMAJ, steps, loop.beat), rng, at, 0.2, 2, 0.5, 0.9, 0.17)
    deep, low, skins = great_drum(sr, rng, 48, 2.6), great_drum(sr, rng, 72, 1.2, 0.2), hand_drum(sr, rng, 125)
    loop.rhythm(deep, "9.......9.......", rng, 0, 40, gain=0.42, room=0.5)
    loop.rhythm(deep, "9.....7.9...7...", rng, 40, 104, gain=0.5, room=0.5)
    loop.rhythm(low, "....6...6..56.6.", rng, 16, 104, gain=0.3, pan=-0.35, room=0.4)
    loop.rhythm(low, "6.5.7.5.6.5.7.77", rng, 56, 104, gain=0.22, pan=0.4, room=0.4)
    loop.rhythm(skins, "3.5.5.7.3.5.7.77", rng, 40, 104, gain=0.18, pan=0.3, room=0.35)
    loop.rhythm(skins, "3575557535755777", rng, 72, 104, gain=0.15, pan=-0.3, room=0.35)
    loop.rhythm(cymbal(sr, rng, 1500, 2.2), "7...............", rng, 40, 104, gain=0.07, room=0.7)
    theme = phrase(sa, KHAMAJ, THEME, loop.beat)
    answer = phrase(sa, KHAMAJ, ANSWER, loop.beat)
    lift = [(at, length, f * 2, loud) for at, length, f, loud in theme]
    ensemble(loop, bowed, theme, rng, 24, 0.24, 3, 0.6, 0.5, bright=0.35)
    ensemble(loop, bowed, answer, rng, 40, 0.26, 3, 0.6, 0.5, bright=0.5)
    ensemble(loop, singer, answer, rng, 40, 0.2, 3, 0.8, 0.7)
    ensemble(loop, bowed, theme, rng, 56, 0.28, 3, 0.7, 0.5, bright=0.7)
    ensemble(loop, singer, lift, rng, 56, 0.24, 4, 0.9, 0.7)
    rise = phrase(sa, KHAMAJ, [(4, 2), (5, 2), (6, 2), (7, 4), (8, 2), (9, 4), (8, 1), (7, 1), (8, 2), (7, 7)], loop.beat)
    ensemble(loop, bowed, rise, rng, 72, 0.3, 4, 0.7, 0.5, bright=0.85)
    ensemble(loop, singer, rise, rng, 72, 0.3, 4, 0.9, 0.7)
    pads(loop, bowed, sa / 2, KHAMAJ, [((0, 4), 24), ((0, 4), 8), ((3, 7), 4), ((0, 4), 4), ((4, 8), 8), ((3, 5), 4), ((4, 6), 4),
                                       ((0, 4), 8), ((3, 7), 4), ((0, 4), 4), ((3, 7), 8), ((4, 8), 8), ((0, 4, 7), 12)],
         rng, 0, 0.11, bright=0.25)
    return loop.mix(rng, 2.8, 0.5)


def cave(sr, rng):
    loop, sa = Loop(sr, 80, 60), 65.41
    t = np.arange(loop.n) / sr
    # The drone fits a whole number of cycles into the loop, so it never breaks off.
    for ratio, gain, swell, side in ((1, 0.2, 3, 0), (1.003, 0.13, 5, 0.5), (2, 0.07, 4, -0.5), (2.995, 0.035, 7, 0.3), (4, 0.02, 9, -0.3)):
        tone = s.harmonics(s.loop_rate(sa * ratio, loop.n, sr), (1, 0.4, 0.22, 0.1), loop.n, sr)
        loop.add(tone * (0.65 + 0.35 * np.sin(2 * np.pi * swell * t / t[-1] + 5 * side)), 0, gain, side, 0.25)
    for at, step in ((3, 5), (13, 3), (15.5, 7), (27, 4), (38, 5), (41, 8), (53, 2), (63, 6), (66, 5)):
        loop.add(temple_bell(hz(sa * 4, MALKAUNS, step), sr, rng, 8.0, 0.3), at, 0.2, rng.uniform(-0.7, 0.7), 1.0)
    pads(loop, singer, sa * 2, MALKAUNS, [((0,), 9), ((-1,), 9)], rng, 20, 0.09, 3, vowel=(330, 750, 2300), attack=2.5, release=2.5)
    pads(loop, singer, sa * 2, MALKAUNS, [((1,), 8), ((0,), 12)], rng, 48, 0.09, 3, vowel=(330, 750, 2300), attack=2.5, release=2.5)
    for at in (9, 33.5, 60, 74):
        loop.add(great_drum(sr, rng, 38, 3.5, 0.02, 0.15)[0], at, 0.2, 0, 1.0)
    return loop.mix(rng, 5.5, 0.55)


def ashoka(sr, rng):
    loop, sa = Loop(sr, 60, 48), 130.81
    drone(loop, sa, rng, every=1.25, gain=0.09, room=0.6)
    say = lambda steps, at, gain=0.3: ensemble(loop, bowed, phrase(sa * 2, SHIVARANJANI, steps, loop.beat), rng, at, gain,
                                               1, 0, 0.7, glide=0.2, attack=0.28, release=0.5, vibrato=0.24, bright=0.22)
    say([(2, 3, .8), (1, 1, .6), (0, 4, .7)], 3)
    say([(2, 1.5, .8), (3, 3.5, 1), (2, 1, .7), (1, 3, .7)], 15)
    say([(4, 1, .8), (5, 3.5, 1), (4, 1, .8), (3, 1.5, .8), (2, 3, .7)], 29)
    say([(3, 1, .7), (2, 1.5, .8), (1, 1.5, .6), (-1, 1, .6), (0, 5, .7)], 44)
    for at, step in ((0, 0), (11.5, 5), (12.5, 3), (25.5, 7), (26.5, 6), (27.5, 5), (40, 3), (41, 2), (42, 1), (56, 5)):
        strum(loop, lute, [(0, 0, hz(sa * 2, SHIVARANJANI, step), 1)], rng, at, 0.1, 0.35, 0.8, bright=0.4, buzz=0.05, seconds=3.5)
    pads(loop, bowed, sa / 2, SHIVARANJANI, [((0, 3), 15), ((0, 4), 14), ((0, 5), 15), ((0, 3), 16)], rng, gain=0.06,
         bright=0.0, attack=2.5, release=2.5)
    return loop.mix(rng, 3.8, 0.6)


def battle(sr, rng):
    loop, sa = Loop(sr, 160, 138), 82.41
    deep, low, skins = great_drum(sr, rng, 50, 1.8, 0.15), great_drum(sr, rng, 75, 0.9, 0.3), hand_drum(sr, rng, 135)
    loop.rhythm(deep, "9.....9...7.....9.....9.7...7.7.", rng, 0, 160, gain=0.5, room=0.35)
    loop.rhythm(low, "..5.7..5..5.7.55", rng, 0, 160, gain=0.3, pan=-0.35, room=0.3)
    loop.rhythm(skins, "7353735373537357", rng, 0, 64, gain=0.17, pan=0.35, room=0.25)
    loop.rhythm(skins, "7355735573557777", rng, 80, 160, gain=0.2, pan=0.35, room=0.25)
    loop.rhythm(cymbal(sr, rng, 1500, 1.8), "8...............", rng, 32, 160, step=0.5, gain=0.07, pan=-0.3, room=0.5)
    roots = [0, 0, 5, 4, 0, 0, 3, 4]
    for bar in range(40):
        root = roots[(bar // 2) % 8]
        steps = [(root + up, .5, loud) for up, loud in ((0, 1), (0, .6), (2, .8), (0, .6), (4, .9), (2, .6), (0, .8), (1, .7))]
        if not 16 <= bar < 20:
            ensemble(loop, bowed, phrase(sa, KIRWANI, steps, loop.beat), rng, bar * 4, 0.17, 2, 0.45, 0.2, 0.02,
                     takes=2, attack=0.03, release=0.06, glide=0.02, vibrato=0.0, bright=0.45)
    charge = [(4, 3), (5, .5), (4, .5), (2, 2), (4, 2), (7, 3), (6, .5), (7, .5), (5, 2), (4, 2)]
    stand = [(2, 2), (3, 1), (4, 1), (5, 3), (4, 1), (3, 2), (2, 1), (1, 1), (0, 4)]
    peak = [(7, 3), (8, 1), (9, 3), (8, 1), (7, 2), (6, 1), (5, 1), (6, 2), (4, 2)]
    for at, steps, sung in ((16, charge, 0), (32, stand, 0), (48, charge, 1), (80, charge, 1), (96, stand, 1), (112, peak, 1), (128, charge, 1),
                            (144, stand, 1)):
        notes = phrase(sa * 2, KIRWANI, steps, loop.beat)
        ensemble(loop, bowed, notes, rng, at, 0.24, 4, 0.7, 0.45, attack=0.09, bright=0.8, lead=0.05)
        if sung:
            ensemble(loop, singer, notes, rng, at, 0.24, 4, 0.9, 0.6, attack=0.16)
    ensemble(loop, conch, [(0, 12 * loop.beat, sa * 2, 1.0)], rng, 65, 0.24, 2, 0.5, 0.8, 0.17)
    return loop.mix(rng, 1.8, 0.5)


def flight(sr, rng):
    loop, sa = Loop(sr, 144, 120), 146.83
    roots = [0, 4, 1, 4, 0, 5, 3, 4]
    for bar in range(48):
        root = roots[(bar // 2) % 8]
        steps = [(root + up, .5, loud) for up, loud in ((0, 1), (4, .7), (7, .8), (9, .7), (7, .7), (4, .6))]
        strum(loop, lute, phrase(sa, YAMAN, steps, loop.beat), rng, bar * 3, 0.13, -0.35 if bar % 2 else 0.35, 0.4,
              bright=0.5, buzz=0.05, seconds=1.6)
    changes = [((root - 7, root - 3, root), 6) for root in roots]
    pads(loop, bowed, sa, YAMAN, changes * 3, rng, gain=0.075, bright=0.35, attack=0.5, release=0.8)
    soar = [(4, 6), (7, 3), (6, 2), (5, 1), (4, 5), (2, 1), (3, 3), (4, 3)]
    wide = [(7, 5), (8, 1), (9, 4), (8, 1), (7, 1), (6, 3), (5, 3), (4, 6)]
    # The theme in three: the same steps, stretched to 24 beats.
    theme = [(0, 4.5), (4, 1.5), (5, 3), (4, 1.5), (2, 1.5), (3, 4.5), (1, 1.5), (0, 6)]
    for at, steps, up in ((0, soar, 2), (24, wide, 2), (48, theme, 4), (96, soar, 2), (120, wide, 2)):
        notes = phrase(sa * up, YAMAN, steps, loop.beat)
        ensemble(loop, bowed, notes, rng, at, 0.2, 4, 0.7, 0.6, bright=0.65)
        if at:
            ensemble(loop, singer, notes, rng, at, 0.2, 4, 0.9, 0.7)
    for at, steps in ((72, [(9, 3, .9), (8, 1.5, .8), (7, 1.5, .8), (8, 6, 1), (7, 3, .8), (6, 1.5, .8), (5, 1.5, .8), (4, 6, .9)]), (120, wide)):
        ensemble(loop, flute, phrase(sa * 2, YAMAN, steps, loop.beat), rng, at, 0.22, 1, 0, 0.7)
    deep, low = great_drum(sr, rng, 55, 2.2, 0.1), great_drum(sr, rng, 82, 1.0, 0.2)
    for start, stop in ((24, 72), (96, 144)):
        loop.rhythm(deep, "9.......7...", rng, start, stop, gain=0.36, room=0.5)
        loop.rhythm(low, "....5.6...55", rng, start, stop, gain=0.22, pan=-0.3, room=0.4)
        loop.rhythm(cymbal(sr, rng, 1600, 2.4), "8" + "." * 47, rng, start, stop, gain=0.07, pan=0.3, room=0.8)
    loop.rhythm(rattle(sr, rng), "5.3.4.3.4.3.", rng, 24, 144, gain=0.045, pan=0.5, room=0.3)
    return loop.mix(rng, 3.0, 0.45)


def title(sr, rng):
    loop, sa = Loop(sr, 88, 72), 130.81
    drone(loop, sa, rng, every=1.0, gain=0.13)
    ensemble(loop, conch, phrase(sa * 2, CHARUKESHI, [(0, 5, .8)], loop.beat), rng, 0, 0.12, 1, 0, 1.0, 0.17)
    theme, answer = (phrase(sa, CHARUKESHI, steps, loop.beat) for steps in (THEME, ANSWER))
    up = lambda notes: [(at, length, f * 2, loud) for at, length, f, loud in notes]
    ensemble(loop, flute, up(theme), rng, 8, 0.15, 1, 0, 0.7, glide=0.14)
    ensemble(loop, bowed, theme, rng, 24, 0.24, 3, 0.6, 0.6, bright=0.3)
    ensemble(loop, bowed, answer, rng, 40, 0.26, 3, 0.6, 0.6, bright=0.5)
    ensemble(loop, singer, answer, rng, 40, 0.2, 3, 0.8, 0.8)
    ensemble(loop, bowed, up(theme), rng, 56, 0.24, 4, 0.7, 0.6, bright=0.6)
    ensemble(loop, singer, up(theme), rng, 56, 0.26, 4, 0.9, 0.8)
    ensemble(loop, flute, phrase(sa * 2, CHARUKESHI, [(4, 2, .8), (2, 1, .7), (3, 1, .7), (1, 2, .7), (0, 6, .6)], loop.beat), rng, 73, 0.14,
             1, 0, 0.8, glide=0.14)
    pads(loop, bowed, sa / 2, CHARUKESHI, [((0, 4), 24), ((0, 4), 4), ((5, 9), 4), ((3, 7), 4), ((0, 4), 4), ((4, 8), 4), ((5, 9), 4),
                                           ((0, 4), 4), ((4, 8), 4), ((0, 4), 4), ((5, 9), 4), ((3, 7), 4), ((0, 4), 4), ((0, 4), 16)],
         rng, 0, 0.1, bright=0.2)
    loop.rhythm(great_drum(sr, rng, 48, 2.8, 0.05), "9.....5.7.......", rng, 24, 72, gain=0.36, room=0.6)
    loop.rhythm(hand_drum(sr, rng, 110), "..3.5...3.4.5.3.", rng, 40, 72, gain=0.13, pan=0.3, room=0.5)
    for at, step in ((7, 7), (23, 4), (39, 7), (55, 11), (72, 7), (86, 4)):
        loop.add(temple_bell(hz(sa * 2, CHARUKESHI, step), sr, rng), at, 0.06, rng.uniform(-0.5, 0.5), 0.9)
    return loop.mix(rng, 3.2, 0.55)


# id: (function, loudness in LUFS)
PIECES = {
    "dawn": (dawn, -21), "forest": (forest, -20), "night_city": (night_city, -18), "duel": (duel, -16),
    "muster": (muster, -17), "cave": (cave, -22), "ashoka": (ashoka, -21), "battle": (battle, -16),
    "flight": (flight, -17), "title": (title, -18),
}
