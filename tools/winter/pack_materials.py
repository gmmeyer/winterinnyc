"""Cuts the scanned material atlases into webp layers for the web engine:
web/public/materials/{d,s}<layer>_{1024,512}.webp (see make_materials.py)."""
import sys
from PIL import Image
for name, key in (("detail", "d"), ("surface", "s")):
    atlas = Image.open(f"assets/winter/materials/{name}.png").convert("RGBA")
    for layer in range(12):
        x, y = layer % 4 * 1024, layer // 4 * 1024
        tile = atlas.crop((x, y, x + 1024, y + 1024))
        for size in (1024, 512):
            t = tile if size == 1024 else tile.resize((size, size), Image.BOX)
            t.save(f"web/public/materials/{key}{layer}_{size}.webp", quality=88, method=4, exact=True)
