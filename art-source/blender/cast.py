"""Who is who: the body, fur, hair and colours of every figure. Colours are linear."""

HERO = {"torso-muscle-pectoral-incr": 1.0, "torso-muscle-dorsi-incr": .9, "torso-vshape-incr": .5, "torso-scale-depth-incr": .4, "measure-shoulder-dist-incr": .6, "x-upperarm-muscle-incr": 1.2,
        "x-upperarm-shoulder-muscle-incr": 1.4, "x-lowerarm-muscle-incr": 1.3, "x-upperleg-muscle-incr": 1.0, "x-lowerleg-muscle-incr": 1.0,
        "neck-scale-horiz-incr": 1.3, "neck-scale-depth-incr": 1.1, "neck-scale-vert-decr": .7, "measure-upperarm-length-incr": .3, "measure-lowerarm-length-incr": .35, "x-hand-fingers-diameter-incr": .8}
VANARA = {"head-round": .15, "nose-hump-decr": .5, "nose-greek-decr": .5, "nose-curve-concave": .8, "nose-scale-vert-decr": .3, "nose-scale-depth-decr": .5, "nose-flaring-incr": .4,
          "nose-nostrils-angle-up": .8, "nose-point-up": .6, "nose-trans-up": .5, "nose-width2-incr": .5, "nose-point-width-incr": .5, "nose-septumangle-incr": .5,
          "mouth-scale-horiz-incr": 1.0, "mouth-trans-down": .7, "mouth-philtrum-volume-incr": 1.0, "mouth-upperlip-height-decr": .5, "mouth-lowerlip-height-decr": .3, "mouth-laugh-lines-out": .5, "mouth-angles-down": .2,
          "eyebrows-trans-forward": .7, "eyebrows-trans-down": .5, "eyebrows-angle-up": .35, "x-cheek-bones-incr": .8, "x-eye-corner2-up": .3, "x-eye-scale-incr": .4, "x-eye-trans-in": .45, "x-eye-bag-incr": .5,
          "chin-height-incr": .35, "chin-width-incr": .8, "chin-bones-incr": .5, "x-ear-scale-incr": .6, "x-ear-wing-incr": .7, "x-ear-shape-round": 1, "x-ear-trans-up": .4, "x-ear-lobe-decr": .2}

CAST = {
    "hanuman": dict(
        height=2.10, macro=dict(gender=1, age=0.56, muscle=1.0, weight=0.52, proportions=0.6, height=0.62, race=dict(asian=.5, caucasian=.5)),
        targets={**HERO, **VANARA}, muzzle=0.95, mass=1.0, carve=0.9,
        skin="toigo_light_skin_male_bronze", tone=(0.205, 0.098, 0.044), face=(0.235, 0.092, 0.050), palm=(0.18, 0.080, 0.050),
        fur=(0.150, 0.066, 0.024), tips=(0.46, 0.245, 0.085), back=(0.060, 0.026, 0.011), length=1.0,
        hair=dict(tone=(0.030, 0.013, 0.007), tips=(0.11, 0.050, 0.020), length=0.52, locks=1.0),
        beard=dict(length=0.13), tail=True, iris=(0.42, 0.19, 0.035)),
}
