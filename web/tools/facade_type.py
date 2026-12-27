# /// script
# dependencies = ["pillow", "numpy", "scipy", "uharfbuzz"]
# ///
"""uv run tools/facade_type.py — bake the kerning as well as the outlines.

One signed-distance glyph run per cell. Only the WebP is shipped. The fonts
and SIL Open Font License links are listed in CREDITS.md.
"""
from io import BytesIO
from pathlib import Path
from urllib.request import urlopen

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt
import uharfbuzz as hb

BASE = "https://raw.githubusercontent.com/google/fonts/d50d12f162efc7bde4ce60f64b03949c56c9f317/ofl/"
FILES = ("overpass/Overpass%5Bwght%5D.ttf", "anton/Anton-Regular.ttf", "alfaslabone/AlfaSlabOne-Regular.ttf")
# Seven names per business, in the same order as the WGSL display cases.
RUNS = (
    ("Rye & Rue", "FOUR CRUMBS", "Lark Oven", "BUN & BELL", "Bake No. 8", "MILL LOAF", "Puff Bird"),
    ("NIGHT GRILL", "June Diner", "EGG & RAIL", "MUG DINER", "Red Spoon", "COUNTER 17", "Wren Diner"),
    ("ELM DELI", "PETAL MART", "Finch Deli", "9TH MARKET", "Pike Foods", "DELI 313", "FIR GROCERY"),
    ("BAY Rx", "LARK DRUGS", "HILL Rx", "FIR PHARMACY", "FEN Rx", "VALE DRUGS", "QUAY Rx"),
    ("Iris & Ash", "SEAM SIX", "Rue Merle", "THREAD 29", "NELL & JUNE", "Twill East", "WARP Nº 7"),
    ("ARC BANK", "VALE TRUST", "CEDAR SAVINGS", "BOW BANK", "SPAN TRUST", "MINTON BANK", "DELTA QUAY"),
    ("The Otter", "TAP 53", "THE KESTREL", "Night Acre", "Fox & Fife", "COPPER BAR", "Bar Finch"),
    ("SUDS 24", "WEST WASH", "SPIN 63", "COIN & FOAM", "SPIN MART", "WASH BAY", "WASH LOOP"),
    ("PURE PRESS", "ELM CLEANERS", "Cuff & Pin", "FOLD 19", "IVY CLEANERS", "VIOLET PRESS", "LARK CLEANERS"),
    ("GLOW", "SNOW", "LIVE", "PLAY", "NOIR", "RISE", "OPEN"),
    tuple("0123456789"),
)
FACES = ("2121212", "1201212", "0121211", "0101010", "2021020", "0010010",
         "2102212", "0101010", "0120101", "0210201", "0000000000")
W, H, SS = 256, 48, 4


def typeface(file):
    data = urlopen(BASE + file, timeout=20).read()
    font = ImageFont.truetype(BytesIO(data), 280)
    shaper = hb.Font(hb.Face(data))
    shaper.scale = (280 * 64, 280 * 64)
    if file.startswith("overpass/"):
        font.set_variation_by_axes([840])
        shaper.set_variations({"wght": 840})
    return font, shaper


def field(text, font, shaper):
    buf = hb.Buffer()
    buf.add_str(text)
    buf.guess_segment_properties()
    hb.shape(shaper, buf, {"liga": False})
    image = Image.new("L", (4096, 512))
    draw = ImageDraw.Draw(image)
    x = 64
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        assert info.codepoint
        draw.text((x + pos.x_offset / 64, 352), text[info.cluster], font=font, anchor="ls", fill=255)
        x += pos.x_advance / 64
    ink = image.crop(image.getbbox())
    ratio = min((W - 16) / ink.width, 36 / ink.height)
    ink = ink.resize((round(ink.width * ratio * SS), round(ink.height * ratio * SS)), Image.Resampling.LANCZOS)
    box = Image.new("L", (W * SS, H * SS))
    box.paste(ink, ((W * SS - ink.width) // 2, (H * SS - ink.height) // 2))
    mask = np.asarray(box) > 127
    sd = distance_transform_edt(mask) - distance_transform_edt(~mask)
    sd = sd.reshape(H, SS, W, SS).mean(axis=(1, 3)) / SS
    return Image.fromarray(np.clip(128 + 32 * sd, 0, 255).astype(np.uint8))


if __name__ == "__main__":
    fonts = list(map(typeface, FILES))
    atlas = Image.new("L", (4 * W, 20 * H))
    i = 0
    for group, styles in zip(RUNS, FACES, strict=True):
        for text, face in zip(group, styles, strict=True):
            atlas.paste(field(text, *fonts[int(face)]), (i % 4 * W, i // 4 * H))
            i += 1
    assert i == 80
    out = Path(__file__).resolve().parents[1] / "public/materials/facade_type.webp"
    atlas.save(out, quality=90, method=6)
    print(out, out.stat().st_size)
    assert out.stat().st_size < 150_000
