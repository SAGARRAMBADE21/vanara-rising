"""The Vanaras: one body and one head, shaped by a few numbers for each of them. Front is +Y, right hand is +X, metres."""
import numpy as np
from sculpt import *

# Joints of a figure 1.90 m tall.
JOINTS = {
    "hips": (0, 0, 1.00), "spine": (0, -0.012, 1.13), "chest": (0, -0.022, 1.31), "neck": (0, -0.034, 1.525), "head": (0, -0.004, 1.622), "top": (0, 0.0, 1.87),
    "shoulder.R": (0.035, -0.01, 1.485), "upper_arm.R": (0.222, -0.030, 1.480), "forearm.R": (0.408, -0.045, 1.245), "hand.R": (0.550, 0.010, 1.030), "fingers.R": (0.602, 0.040, 0.945), "tips.R": (0.632, 0.066, 0.888), "ends.R": (0.640, 0.092, 0.842),
    "thumb.R": (0.552, 0.044, 0.985), "thumb_end.R": (0.566, 0.098, 0.930),
    "thigh.R": (0.108, 0.0, 0.955), "shin.R": (0.142, 0.018, 0.520), "foot.R": (0.150, -0.028, 0.092), "toes.R": (0.166, 0.118, 0.028), "toe_end.R": (0.174, 0.205, 0.022),
}


def body(c, J, heavy=1.0, fat=0.0):
    """Trunk, arms and legs of a strong man, muscle by muscle."""
    j = {k: np.array(v, float) for k, v in J.items()}
    P = lambda bone, x, y, z: j[bone] + V3(x, y, z)
    h = heavy
    # Trunk
    c.blob((0, -0.020, 1.335), (0.158 * h, 0.112 * h, 0.180), "chest", 0.05, False)
    c.blob((0, 0.000, 1.140), (0.132 * h, 0.094 * h, 0.150), "spine", 0.07, False)
    c.blob((0, -0.005, 0.985), (0.148 * h, 0.106 * h, 0.105), "hips", 0.06, False)
    if fat:
        c.blob((0, 0.040, 1.095), (0.13 * h, 0.09 * (1 + fat), 0.13), "spine", 0.06, False)
    c.blob((0, -0.004, 1.440), (0.150 * h, 0.078 * h, 0.072), "chest", 0.040, False)
    c.blob((0.080 * h, 0.066 * h, 1.388), (0.088 * h, 0.034 * h, 0.066), "chest", 0.018, axes=turn(-12, 10, -20), power=2.5)   # chest muscle
    c.cone((0.100 * h, 0.062 * h, 1.420), (0.238 * h, 0.006, 1.420), 0.042 * h, 0.026 * h, "chest", 0.026, squash=((0, 1, 0.2), 0.75))
    c.cone((0.110 * h, -0.070, 1.330), (0.238 * h, -0.052, 1.415), 0.050 * h, 0.030 * h, "chest", 0.030)                    # back muscle to the arm
    c.blob((0.142 * h, -0.040, 1.300), (0.044 * h, 0.066 * h, 0.125), "chest", 0.030, axes=turn(6, -10, 0))                 # side of the back
    c.blob((0.080 * h, -0.108, 1.390), (0.080 * h, 0.030 * h, 0.095), "chest", 0.024, axes=turn(-8, 22, 12))                # shoulder blade
    c.cone((0.030, -0.112, 1.40), (0.030, -0.078, 1.06), 0.030 * h, 0.028 * h, "chest", 0.022)                              # beside the spine
    c.cone((0.032, -0.080, 1.10), (0.034, -0.080, 0.98), 0.029 * h, 0.026 * h, "spine", 0.022)
    c.cone((0.014, -0.052, 1.585), (0.190 * h, -0.044, 1.496), 0.046 * h, 0.040 * h, "chest", 0.045)                        # neck to shoulder
    c.blob((0.050, -0.085, 1.470), (0.095 * h, 0.046 * h, 0.090), "chest", 0.040, axes=turn(12, 0, 0))
    for row, (z, y, w, t) in enumerate(((1.262, 0.082, 0.040, 0.026), (1.200, 0.086, 0.040, 0.027), (1.136, 0.086, 0.038, 0.027), (1.050, 0.082, 0.040, 0.050))):
        c.blob((0.036, (y + 0.004) * (0.5 + 0.5 * h), z), (w, 0.020, t), "spine" if row else "chest", 0.012, power=2.6)       # belly
    for i in range(4):                                                                                                      # ribs' saw teeth
        c.blob((0.128 * h - i * 0.006, 0.050 - i * 0.004, 1.285 - i * 0.034), (0.030, 0.017, 0.014), "chest" if i < 2 else "spine", 0.012, axes=turn(0, 30, -48))
    c.blob((0.116 * h, 0.034, 1.085), (0.034 * h, 0.058, 0.074), "spine", 0.024, axes=turn(8, 6, 0))                          # flank
    c.blob((0.078, -0.072, 0.925), (0.080 * h, 0.066 * h, 0.088), "hips", 0.030, axes=turn(0, 8, 0))                         # seat
    c.cone((0.014, 0.064 * h, 1.474), (0.176 * h, 0.022, 1.506), 0.011, 0.013, "chest", 0.024)                                   # collar bone
    c.cone((0.0, 0.098, 1.44), (0.0, 0.106, 1.30), 0.008, 0.007, "chest", 0.020, False, cut=True)                            # furrow of the chest
    c.cone((0.0, 0.112, 1.28), (0.0, 0.108, 1.09), 0.006, 0.005, "spine", 0.014, False, cut=True)
    c.cone((0.0, -0.152, 1.42), (0.0, -0.112, 1.02), 0.012, 0.010, "chest", 0.030, False, cut=True)                          # furrow of the back
    c.blob((0, 0.112, 1.095), (0.007, 0.012, 0.010), "spine", 0.008, False, cut=True)                                        # navel
    # Neck
    c.cone(P("neck", 0, -0.012, -0.05), P("head", 0, -0.012, 0.02), 0.078 * h, 0.070 * h, "neck", 0.04, False)
    c.cone((0.018, 0.050, 1.490), (0.068, -0.026, 1.640), 0.015 * h, 0.019 * h, "neck", 0.020)
    # Arm
    s, e, w = j["upper_arm.R"], j["forearm.R"], j["hand.R"]
    u = unit(e - s)
    out = unit(np.cross(u, (0, 1, 0)))            # away from the body
    if out[0] < 0:
        out = -out
    fwd = unit(np.cross(out, u)); fwd = fwd if fwd[1] > 0 else -fwd
    c.cone(s, e, 0.050 * h, 0.038 * h, "upper_arm.R", 0.03)
    c.blob(s + out * 0.024 + u * 0.040, (0.060 * h, 0.064 * h, 0.098), "upper_arm.R", 0.028, axes=along(s, e))                # shoulder, three heads
    c.blob(s + fwd * 0.040 + u * 0.040 + out * 0.004, (0.036 * h, 0.030 * h, 0.082), "upper_arm.R", 0.014, axes=along(s, e))
    c.blob(s - fwd * 0.042 + u * 0.045 + out * 0.004, (0.036 * h, 0.030 * h, 0.080), "upper_arm.R", 0.014, axes=along(s, e))
    c.blob(s + u * 0.175 + fwd * 0.026, (0.036 * h, 0.034 * h, 0.082), "upper_arm.R", 0.014, axes=along(s, e))                # biceps
    c.blob(s + u * 0.150 - fwd * 0.030 + out * 0.010, (0.035 * h, 0.034 * h, 0.090), "upper_arm.R", 0.014, axes=along(s, e))  # triceps
    c.blob(s + u * 0.170 - fwd * 0.026 - out * 0.020, (0.028 * h, 0.030 * h, 0.085), "upper_arm.R", 0.014, axes=along(s, e))
    v = unit(w - e)
    c.cone(e, w, 0.036 * h, 0.026 * h, "forearm.R", 0.02)
    c.blob(e - unit(u - v) * 0.004 - fwd * 0.022, (0.022, 0.020, 0.026), "forearm.R", 0.018, axes=along(e, w))                 # elbow
    c.blob(e + v * 0.070 + out * 0.020 + fwd * 0.012, (0.032 * h, 0.033 * h, 0.092), "forearm.R", 0.014, axes=along(e, w))    # forearm muscles
    c.blob(e + v * 0.085 - out * 0.020 + fwd * 0.004, (0.028 * h, 0.031 * h, 0.094), "forearm.R", 0.014, axes=along(e, w))
    c.blob(e + v * 0.100 - fwd * 0.018, (0.026 * h, 0.022 * h, 0.095), "forearm.R", 0.012, axes=along(e, w))
    c.cone(e + v * 0.14, w + v * 0.004, 0.027 * h, 0.029 * h, "forearm.R", 0.016, squash=(fwd, 0.86))
    hand(c, j, h)
    # Leg
    t, k, a = j["thigh.R"], j["shin.R"], j["foot.R"]
    d = unit(k - t)
    c.cone(t + V3(0, 0, 0.02), k, 0.086 * h, 0.050 * h, "thigh.R", 0.04)
    c.blob(t + d * 0.200 + V3(0.030, 0.040, 0), (0.050 * h, 0.046 * h, 0.180), "thigh.R", 0.020, axes=along(t, k))            # front of the thigh
    c.blob(t + d * 0.215 + V3(0.058, 0.004, 0), (0.044 * h, 0.056 * h, 0.180), "thigh.R", 0.020, axes=along(t, k))
    c.blob(t + d * 0.335 + V3(-0.036, 0.034, 0), (0.036 * h, 0.036 * h, 0.078), "thigh.R", 0.014, axes=along(t, k))
    c.blob(t + d * 0.330 + V3(0.040, 0.034, 0), (0.030 * h, 0.034 * h, 0.092), "thigh.R", 0.014, axes=along(t, k))
    c.blob(t + d * 0.090 + V3(-0.052, -0.004, 0), (0.046 * h, 0.066 * h, 0.140), "thigh.R", 0.030, axes=along(t, k))          # inside
    c.blob(t + d * 0.225 + V3(0.022, -0.052, 0), (0.038 * h, 0.040 * h, 0.180), "thigh.R", 0.018, axes=along(t, k))           # back
    c.blob(t + d * 0.225 + V3(-0.030, -0.050, 0), (0.036 * h, 0.040 * h, 0.180), "thigh.R", 0.018, axes=along(t, k))
    c.blob(k + V3(0, 0.044, 0.006), (0.030, 0.021, 0.034), "shin.R", 0.016)                                                  # knee cap
    c.blob(k + V3(0, 0.036, -0.055), (0.020, 0.016, 0.022), "shin.R", 0.014)
    q = unit(a - k)
    c.cone(k, a, 0.047 * h, 0.031, "shin.R", 0.024)
    c.cone(k + V3(0.004, 0.034, -0.06), a + V3(0, 0.026, 0.05), 0.016, 0.013, "shin.R", 0.020)                                # shin bone
    c.blob(k + q * 0.125 + V3(-0.024, -0.034, 0), (0.036 * h, 0.040 * h, 0.105), "shin.R", 0.014, axes=along(k, a))           # calf, two heads
    c.blob(k + q * 0.115 + V3(0.028, -0.032, 0), (0.034 * h, 0.038 * h, 0.098), "shin.R", 0.014, axes=along(k, a))
    c.blob(k + q * 0.160 + V3(0.034, 0.010, 0), (0.024 * h, 0.028 * h, 0.120), "shin.R", 0.016, axes=along(k, a))
    c.cone(k + q * 0.24 + V3(0, -0.034, 0), a + V3(0, -0.042, -0.02), 0.017, 0.012, "shin.R", 0.016)                          # tendon
    foot(c, j)


def hand(c, j, h, big=1.12):
    """A strong hand, half closed. Palm looks at the thigh."""
    w, f, m, e = j["hand.R"], j["fingers.R"], j["tips.R"], j["ends.R"]
    v = unit(f - w)
    side = unit(np.cross(v, (1, 0, 0.45)))        # across the knuckles, towards the thumb
    side = side if side[1] > 0 else -side
    back = unit(np.cross(side, v)); back = back if back[0] > 0 else -back
    c.cone(w - v * 0.01, w + v * 0.03, 0.028 * h, 0.030, "hand.R", 0.016, squash=(back, 0.80))
    c.blob(w + v * 0.058, (0.042, 0.021, 0.050), "hand.R", 0.016, axes=np.stack([side, back, v], 1), power=2.7)
    c.blob(w + v * 0.040 + side * 0.026 - back * 0.014, (0.020, 0.017, 0.034), "hand.R", 0.014, axes=np.stack([side, back, v], 1))
    c.blob(w + v * 0.045 - side * 0.026 - back * 0.012, (0.015, 0.014, 0.036), "hand.R", 0.012, axes=np.stack([side, back, v], 1))
    w = np.array(w)
    bend = lambda ang: v * np.cos(np.radians(ang)) - back * np.sin(np.radians(ang))
    for i, (across, start, l, r) in enumerate(((0.030, 0.098, (0.046, 0.028, 0.022), 0.0105), (0.0105, 0.104, (0.051, 0.032, 0.023), 0.0110), (-0.0095, 0.100, (0.047, 0.030, 0.022), 0.0104), (-0.0280, 0.090, (0.037, 0.023, 0.019), 0.0092))):
        p0 = w + v * start + side * across + back * 0.004
        fan = side * across * 0.16 / 0.03
        p1 = p0 + unit(bend(24) + fan * 0.6) * l[0]
        p2 = p1 + bend(62) * l[1]
        p3 = p2 + bend(88) * l[2]
        c.blob(p0 + back * 0.004, (r * 1.18,) * 3, "hand.R", 0.012)
        c.cone(p0, p1, r * 1.08, r * 0.98, "fingers.R", 0.006)
        c.blob(p1, (r * 1.10,) * 3, "fingers.R", 0.006)
        c.cone(p1, p2, r * 0.98, r * 0.90, "tips.R", 0.004)
        c.blob(p2, (r * 0.99,) * 3, "tips.R", 0.004)
        c.cone(p2, p3, r * 0.92, r * 0.78, "tips.R", 0.004)
        c.blob(p3 + unit(np.cross(side, bend(88))) * -0.0 + bend(88) * 0.002, (r * 0.80,) * 3, "tips.R", 0.004)
    t0 = w + v * 0.026 + side * 0.030 - back * 0.010
    t1 = t0 + unit(v * 0.70 + side * 0.62 - back * 0.30) * 0.044
    t2 = t1 + unit(v * 0.88 + side * 0.26 - back * 0.42) * 0.034
    t3 = t2 + unit(v * 0.90 - side * 0.05 - back * 0.50) * 0.025
    c.cone(t0, t1, 0.0165, 0.0130, "thumb.R", 0.012)
    c.cone(t1, t2, 0.0128, 0.0118, "thumb.R", 0.005)
    c.cone(t2, t3, 0.0125, 0.0095, "thumb.R", 0.005)


def foot(c, j):
    a, b = j["foot.R"], j["toes.R"]
    d = unit(V3(*(b - a)[:2], 0))
    side = V3(d[1], -d[0], 0)       # outwards
    c.blob(a + V3(0, 0, -0.004), (0.036, 0.042, 0.040), "foot.R", 0.02)
    c.blob(a + side * 0.033 + V3(0, 0.0, -0.008), (0.012, 0.016, 0.017), "foot.R", 0.012)
    c.blob(a - side * 0.033 + V3(0, 0.006, 0.004), (0.012, 0.016, 0.018), "foot.R", 0.012)
    c.blob(a - d * 0.040 + V3(0, 0, -0.056), (0.034, 0.038, 0.034), "foot.R", 0.024)
    c.cone(a + d * 0.030 + V3(0, 0, -0.018), b - side * 0.012 + V3(0, 0, 0.004), 0.036, 0.024, "foot.R", 0.030)
    c.cone(a - d * 0.02 + side * 0.016 + V3(0, 0, -0.066), b + side * 0.026 - d * 0.02 + V3(0, 0, -0.006), 0.024, 0.020, "foot.R", 0.024)
    c.cone(a + d * 0.06 - side * 0.018 + V3(0, 0, -0.052), b - side * 0.022 + V3(0, 0, -0.002), 0.022, 0.026, "foot.R", 0.024)
    for i, (across, start, l, r) in enumerate(((-0.031, 0.004, 0.056, 0.0155), (-0.009, 0.012, 0.050, 0.0110), (0.009, 0.008, 0.044, 0.0105), (0.025, 0.000, 0.038, 0.0100), (0.039, -0.012, 0.031, 0.0095))):
        p = b + side * across + d * start + V3(0, 0, -0.003)
        q = p + (d + side * across * 1.4) * l * 0.55 + V3(0, 0, 0.004)
        e = p + (d + side * across * 1.4) * l + V3(0, 0, -0.008)
        c.cone(p, q, r * 1.05, r * 1.02, "toes.R", 0.010)
        c.cone(q, e, r * 1.04, r * 0.92, "toes.R", 0.005)
    c.blob(a * V3(1, 1, 0) + d * 0.07 + V3(0, 0, -0.030), (0.09, 0.22, 0.030), "foot.R", 0.006, cut=True)       # flat sole


def head(c, o, muzzle=1.0, jaw=1.0, brow=1.0, nose=1.0, age=0.0, mouth=0.0):
    """o is the head joint. The face of a Vanara: human eyes, strong brow, short broad muzzle."""
    H = lambda x, y, z: np.array(o) + V3(x, y, z)
    b = "head"
    c.blob(H(0, -0.014, 0.142), (0.080, 0.098, 0.084), b, 0.02, False)                       # skull
    c.blob(H(0, 0.040, 0.150), (0.062, 0.050, 0.052), b, 0.03, False)                        # forehead
    c.blob(H(0, 0.020, 0.080), (0.066, 0.066, 0.066), b, 0.03, False)                        # middle of the face
    c.cone(H(0, -0.030, 0.06), H(0, -0.020, -0.13), 0.060, 0.070, "neck", 0.03, False)
    c.cone(H(0.028, 0.040, -0.16), H(0.066, -0.026, 0.045), 0.012, 0.016, "neck", 0.016)
    c.blob(H(0.064, 0.012, 0.128), (0.018, 0.034, 0.036), b, 0.020)                           # temple
    c.cone(H(0.066 * jaw, -0.012, 0.066), H(0.060 * jaw, 0.012, 0.030), 0.017, 0.017, b, 0.02)   # jaw
    c.cone(H(0.060 * jaw, 0.012, 0.030), H(0.018, 0.076, 0.010), 0.017, 0.016, b, 0.022)
    c.blob(H(0, 0.082, 0.009), (0.023 * jaw, 0.016, 0.016), b, 0.018, False)                  # chin
    c.blob(H(0.054, 0.046, 0.092), (0.024, 0.026, 0.016), b, 0.022, axes=turn(0, 18, -28))    # cheek bone
    c.blob(H(0.044, 0.048, 0.060), (0.030, 0.030, 0.034), b, 0.024)                           # cheek
    # Muzzle and mouth
    m = muzzle
    c.blob(H(0, 0.064, 0.053), (0.047 * m, 0.046 * m, 0.036), b, 0.024, False)
    c.blob(H(0.018, 0.088, 0.061), (0.021, 0.019, 0.019), b, 0.014)
    c.cone(H(0.034, 0.090, 0.084), H(0.047, 0.078, 0.050), 0.0040, 0.0030, b, 0.016, cut=True)  # fold beside the nose
    lip = [(0, 0.1105, 0.0455), (0.011, 0.1095, 0.0468), (0.023, 0.1030, 0.0445), (0.034, 0.0920, 0.0415)]
    low = [(0, 0.1070, 0.0338), (0.012, 0.1050, 0.0342), (0.023, 0.0985, 0.0362), (0.033, 0.0905, 0.0398)]
    c.path([H(*p) for p in lip], (0.0056, 0.0058, 0.0048, 0.0030), b, 0.009)
    c.path([H(*p) for p in low], (0.0068, 0.0066, 0.0052, 0.0030), b, 0.009)
    line = [(0, 0.1185, 0.0398), (0.011, 0.1165, 0.0406), (0.023, 0.1090, 0.0400), (0.037, 0.0950, 0.0398), (0.044, 0.0860, 0.0410)]
    c.path([H(x, y, z) for x, y, z in line], (0.0024, 0.0024, 0.0022, 0.0018, 0.0010), b, 0.0035, cut=True)
    c.cone(H(0, 0.1140, 0.066), H(0, 0.1160, 0.052), 0.0024, 0.0030, b, 0.009, False, cut=True)     # groove of the lip
    c.blob(H(0, 0.1040, 0.0205), (0.018, 0.005, 0.0050), b, 0.012, False, cut=True)                 # below the lip
    # Nose: broad and low
    n = nose
    c.path([H(0, 0.0745, 0.128), H(0, 0.0850, 0.110), H(0, 0.0985, 0.092)], (0.0110, 0.0130 * n, 0.0155 * n), b, 0.018, False)
    c.blob(H(0, 0.1045, 0.0830), (0.0150 * n, 0.0110, 0.0110), b, 0.010, False)
    c.blob(H(0.0180 * n, 0.0960, 0.0800), (0.0090 * n, 0.0115, 0.0092), b, 0.008)
    c.blob(H(0.0092 * n, 0.1090, 0.0735), (0.0056, 0.0055, 0.0040), b, 0.004, cut=True, axes=turn(0, 0, -28))
    # Eyes
    E = eye_at(o)
    c.blob(E + V3(0.001, 0.014, 0.002), (0.0225, 0.0130, 0.0130), b, 0.016, cut=True)           # socket
    c.blob(E, (0.0172, 0.0163, 0.0165), b, 0.008)                                               # lids
    c.path([E + V3(-0.0140, 0.0085, 0.0075), E + V3(0.000, 0.0135, 0.0105), E + V3(0.0165, 0.0060, 0.0070)], (0.0024, 0.0032, 0.0032), b, 0.007)     # fold above
    c.path([E + V3(-0.0130, 0.0080, -0.0095), E + V3(0.001, 0.0100, -0.0145), E + V3(0.0155, 0.0030, -0.0100)], (0.0018, 0.0026, 0.0020), b, 0.010)  # bag below
    c.blob(E + V3(0.0004, 0.0150, -0.0012), (0.0140, 0.0110, 0.0050), b, 0.0014, cut=True, axes=turn(0, -6, -12))        # opening
    c.blob(E + V3(-0.0138, 0.0095, -0.0024), (0.0036, 0.0045, 0.0020), b, 0.0014, cut=True)                              # inner corner
    # Brow
    c.path([H(0.008, 0.0855, 0.1310), H(0.028, 0.0880, 0.1375), H(0.048, 0.0750, 0.1365), H(0.064, 0.0480, 0.1270)], (0.0085 * brow, 0.0088 * brow, 0.0085 * brow, 0.0080), b, 0.022)
    c.cone(H(0.0045, 0.0935, 0.1400), H(0.0035, 0.0935, 0.1290), 0.0012, 0.0014, b, 0.006, cut=True)
    c.blob(H(0, 0.0915, 0.1610), (0.040, 0.0030, 0.0032), b, 0.012, False, cut=True)
    c.blob(H(0, 0.0900, 0.1740), (0.036, 0.0030, 0.0032), b, 0.012, False, cut=True)
    # Ear
    r = turn(0, 8, 28)
    e = H(0.086, -0.022, 0.094)
    c.blob(e, (0.0085, 0.0215, 0.0320), b, 0.008, axes=r)
    c.blob(e + r @ V3(0.0085, 0.003, 0.002), (0.0065, 0.0135, 0.0215), b, 0.005, cut=True, axes=r)
    c.path([e + r @ V3(0.006, 0.018, 0.012), e + r @ V3(0.007, 0.008, 0.030), e + r @ V3(0.007, -0.012, 0.026), e + r @ V3(0.006, -0.020, 0.002), e + r @ V3(0.004, -0.010, -0.024)], (0.0032, 0.0040, 0.0042, 0.0038, 0.0044), b, 0.005)
    c.blob(e + r @ V3(0.004, 0.012, -0.004), (0.0045, 0.0045, 0.0070), b, 0.005, axes=r)


def eye_at(o):
    return np.array(o) + V3(0.0320, 0.0735, 0.1130)
