"""Writes Godot import settings for the textures: compressed for video memory, with mipmaps."""
from pathlib import Path

GAME = Path(__file__).resolve().parents[1] / "game"


def write(path, importer, kind, **params):
    res = "res://" + path.relative_to(GAME).as_posix()
    lines = ["[remap]", "", f'importer="{importer}"', f'type="{kind}"', "", "[deps]", "", f'source_file="{res}"', "", "[params]", ""]
    lines += [f"{k.replace('__', '/')}={str(v).lower() if isinstance(v, bool) else v}" for k, v in params.items()]
    target = path.with_name(path.name + ".import")
    if not target.exists():
        target.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


for name in ("ground_colour.webp", "ground_detail.webp"):
    write(GAME / "textures" / name, "2d_array_texture", "CompressedTexture2DArray", compress__mode=2, compress__high_quality=True,
          mipmaps__generate=True, slices__horizontal=1, slices__vertical=7)
for path in list((GAME / "textures").glob("*.webp")) + list((GAME / "textures").glob("*.png")):
    write(path, "texture", "CompressedTexture2D", compress__mode=2, compress__high_quality=True, compress__normal_map=2, mipmaps__generate=True, detect_3d__compress_to=0)
for path in (GAME / "world/terrain").glob("*.png"):
    write(path, "texture", "CompressedTexture2D", compress__mode=0, compress__normal_map=2, mipmaps__generate=True, detect_3d__compress_to=0)
for path in (GAME / "models/nature").glob("*.png"):
    write(path, "texture", "CompressedTexture2D", compress__mode=2, compress__high_quality=True, compress__normal_map=2, mipmaps__generate=True, detect_3d__compress_to=0)
for path in (GAME / "models").rglob("*.glb"):
    write(path, "scene", "PackedScene", meshes__generate_lods=False, meshes__ensure_tangents=False, meshes__create_shadow_meshes=True, meshes__light_baking=0)
