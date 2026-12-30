"""Takes pictures of the open level from fixed places: python unreal/photo.py <folder> [place ...]
A place is x, y (metres on the height map), height above the ground, and the point looked at."""
import io
import json
import math
import os
import sys
import time

from PIL import Image

from call import use

PLACES = {
    "air": ((3750, 3350, 420), (1500, 1500, 150)),
    "floor": ((2750, 2650, 1.7), (2150, 700, 420)),
    "river": ((900, 1750, 1.7), (2650, 1500, 330)),
    "lake": ((2772, 2628, 1.7), (2330, 900, 330)),
    "grove": ((2985, 2425, 1.7), (2800, 2440, 6)),
    "meadow": ((1700, 1500, 1.7), (2215, 300, 480)),
    "lake_air": ((3080, 2960, 190), (2560, 2120, 0)),
    "stream": ((2150, 1500, 1.7), (2215, 300, 600)),
    "fall": ((2262, 760, 6), (2235, 330, 560)),
    "rim": ((3150, 880, 3), (1200, 2600, 250)),
}
land = json.load(open("land/ground.json"))
heights = Image.open("land/ground.png")
folder = sys.argv[1]
os.makedirs(folder, exist_ok=True)
for flag in ("Splines", "BillboardSprites", "SelectionOutline", "Grid"):  # the editor's own lines and icons
    use("EditorToolset.EditorAppToolset/SetShowFlag", flagName=flag, bEnabled=False)
for name in sys.argv[2:] or PLACES:
    (x, y, up), (tx, ty, tz) = PLACES[name]
    wx, wy = (x - 2032) * 100, (y - 2032) * 100
    z = (heights.getpixel((x, y)) - 32768) / 128 * land["scale_z"] + land["location_z_cm"] + up * 100
    dx, dy, dz = (tx - 2032) * 100 - wx, (ty - 2032) * 100 - wy, tz * 100 - z
    at = {"x": wx, "y": wy, "z": z}
    turn = {"pitch": math.degrees(math.atan2(dz, math.hypot(dx, dy))), "yaw": math.degrees(math.atan2(dy, dx)), "roll": 0}
    use("EditorToolset.EditorAppToolset/SetCameraTransform", translation=at, rotation=turn)
    time.sleep(5)  # light, streaming and grass settle; needs calm.py, or an editor window in the background hardly draws
    text, pictures = use("SceneCaptureToolset.SceneCaptureToolset/CaptureEditorViewport")
    path = os.path.join(folder, name + ".jpg")
    Image.open(io.BytesIO(pictures[0])).convert("RGB").save(path, quality=90)
    print(path, "camera height %.0f m" % (z / 100))
