"""Draws the street furniture's printed things (web/public/props) and packs the signs' lettering for the web game.

    uv run --with pillow python tools/winter/make_props_art.py FONT.ttf

FONT is Overpass (SIL Open Font License, github.com/google/fonts, ofl/overpass), which assets/signs already uses.
Everything here is invented: no real brands. props_art.webp is one 2048 x 2048 picture; the rectangles below are
repeated in web/shaders/props.wgsl (ART_*). props_art_1024.webp is the phones'. The sign textures
(assets/signs, tools/citygen/street_signs.py and sign_names.py) are only converted, without loss.
"""
import math, os, random, subprocess, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "web/public/props")
S = 2048
AD = (384, 672)
RECTS = {  # x, y, w, h
    "magazines": (0, 1344, 768, 448), "fascia": (0, 1792, 1024, 96), "stencil": (0, 1888, 512, 96),
    "notices": (512, 1888, 256, 160), "meter": (1536, 0, 256, 384), "compactor": (1792, 0, 256, 256),
    "hand": (1536, 384, 128, 128), "walker": (1664, 384, 128, 128), "map": (1536, 512, 256, 512),
    "menu": (1792, 256, 256, 384), "parking": (1792, 640, 256, 208), "subway": (768, 1344, 768, 128),
    "tablet": (1792, 848, 128, 176), "goods": (768, 1472, 768, 320),
}
random.seed(7)


def font(size, weight=700):
    f = ImageFont.truetype(sys.argv[1], size)
    try: f.set_variation_by_axes([weight])
    except OSError: pass
    return f


def text(d, xy, s, size, fill, weight=800, anchor="mm", width=None):
    while width and font(size, weight).getlength(s) > width: size -= 2
    d.text(xy, s, font=font(size, weight), fill=fill, anchor=anchor)


def fade(size, top, bottom):
    g = Image.new("RGB", (1, size[1]))
    for y in range(size[1]):
        t = y / size[1]
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    return g.resize(size)


def flakes(d, w, h, n, fill, big=5):
    for _ in range(n):
        x, y, r = random.random() * w, random.random() * h, 1 + random.random() * big
        d.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def glow(im, xy, r, color, strength=0.9):
    m = Image.new("L", im.size, 0)
    ImageDraw.Draw(m).ellipse((xy[0] - r, xy[1] - r, xy[0] + r, xy[1] + r), fill=int(255 * strength))
    im.paste(Image.new("RGB", im.size, color), (0, 0), m.filter(ImageFilter.GaussianBlur(r * 0.6)))


def ads():
    w, h = AD[0] * 2, AD[1] * 2
    c = w / 2
    out = []
    # Cocoa.
    im = fade((w, h), (196, 92, 52), (120, 40, 28)); glow(im, (c, 800), 330, (244, 170, 96)); d = ImageDraw.Draw(im)
    for k in range(3):
        pts = [(c - 110 + k * 110 + 34 * math.sin(t / 26 + k), 570 - t) for t in range(0, 170, 4)]
        d.line(pts, fill=(255, 226, 190), width=16, joint="curve")
    d.ellipse((c + 150, 690, c + 330, 900), outline=(250, 240, 226), width=42)
    d.rounded_rectangle((c - 220, 610, c + 220, 990), 70, fill=(250, 240, 226)); d.ellipse((c - 220, 570, c + 220, 680), fill=(250, 240, 226))
    d.ellipse((c - 190, 586, c + 190, 664), fill=(84, 40, 24))
    for x, y in ((-90, 606), (-10, 596), (70, 612)): d.rounded_rectangle((c + x - 34, y - 6, c + x + 34, y + 40), 14, fill=(255, 250, 244))
    text(d, (c, 190), "HOT COCOA", 150, (255, 240, 220), 900, width=w - 90); text(d, (c, 310), "is a food group.", 74, (255, 214, 170), 500)
    text(d, (c, 1130), "Marlow & Pine", 84, (255, 240, 220), 800); text(d, (c, 1220), "Two blocks that way", 52, (255, 206, 160), 500); out.append(im)
    # Winter lights.
    im = fade((w, h), (10, 16, 48), (70, 48, 110)); d = ImageDraw.Draw(im); flakes(d, w, 900, 130, (190, 200, 235), 4)
    x = 0
    while x < w:
        b = random.randint(46, 110); t = random.randint(560, 880)
        d.rectangle((x, t, x + b, h), fill=(16, 16, 40))
        for wy in range(t + 24, h - 300, 34):
            for wx in range(x + 12, x + b - 14, 24):
                if random.random() < 0.45: d.rectangle((wx, wy, wx + 11, wy + 17), fill=(250, 206, 120))
        x += b
    for row, sag in ((420, 90), (520, 130)):
        pts = [(q * w / 40, row + sag * (1 - (2 * q / 40 - 1) ** 2)) for q in range(41)]
        d.line(pts, fill=(30, 30, 50), width=6)
        for q in range(1, 40, 3):
            col = [(255, 90, 80), (255, 210, 90), (90, 220, 140), (110, 170, 255)][q // 3 % 4]
            glow(im, pts[q], 26, col); d = ImageDraw.Draw(im); d.ellipse((pts[q][0] - 13, pts[q][1] - 4, pts[q][0] + 13, pts[q][1] + 30), fill=col)
    text(d, (c, 150), "WINTER", 190, (255, 255, 255), 900, width=w - 90); text(d, (c, 310), "LIGHTS", 190, (255, 214, 110), 900, width=w - 90)
    d.rectangle((0, 1120, w, h), fill=(255, 214, 110)); text(d, (c, 1190), "Every night until spring", 62, (24, 20, 56), 800); text(d, (c, 1275), "Free. Bring a hat.", 52, (24, 20, 56), 500); out.append(im)
    # Boots.
    im = fade((w, h), (232, 226, 212), (206, 196, 178)); d = ImageDraw.Draw(im)
    d.ellipse((90, 420, w - 90, 1010), fill=(214, 84, 48))
    boot = [(250, 400), (470, 400), (480, 700), (640, 780), (690, 860), (690, 930), (240, 930), (250, 700)]
    d.polygon(boot, fill=(70, 42, 28)); d.rounded_rectangle((226, 925, 706, 985), 18, fill=(30, 24, 22)); d.rounded_rectangle((236, 380, 484, 440), 24, fill=(238, 228, 206))
    for y in range(480, 740, 52): d.line((392, y, 482, y + 22), fill=(236, 196, 110), width=12); d.line((392, y + 22, 482, y), fill=(236, 196, 110), width=12)
    text(d, (c, 170), "SLUSH", 200, (40, 32, 30), 900, width=w - 100); text(d, (c, 312), "happens.", 96, (214, 84, 48), 700)
    text(d, (c, 1120), "HALLORAN BOOT CO.", 72, (40, 32, 30), 900, width=w - 90); text(d, (c, 1206), "Waterproof since the last puddle", 44, (90, 74, 64), 500); out.append(im)
    # Skating.
    im = fade((w, h), (28, 108, 158), (190, 226, 240)); d = ImageDraw.Draw(im); flakes(d, w, h, 170, (236, 246, 252), 7)
    for r in range(6): d.arc((40 - r * 30, 760 - r * 14, w - 40 + r * 30, 1080 + r * 30), 10 + r * 9, 165 - r * 5, fill=(255, 255, 255), width=7)
    d.polygon([(300, 480), (420, 480), (430, 700), (560, 770), (580, 830), (280, 830)], fill=(250, 250, 250)); d.polygon([(300, 480), (420, 480), (421, 520), (300, 520)], fill=(206, 48, 60))
    d.line((300, 832, 300, 880), fill=(60, 70, 84), width=14); d.line((540, 832, 540, 880), fill=(60, 70, 84), width=14); d.line((250, 886, 610, 886), fill=(60, 70, 84), width=18)
    text(d, (c, 170), "THE ICE", 180, (255, 255, 255), 900, width=w - 100); text(d, (c, 320), "IS IN", 180, (255, 255, 255), 900)
    text(d, (c, 1180), "Skate rentals, ten to ten", 60, (18, 66, 104), 800); text(d, (c, 1262), "Falling down is included", 48, (18, 66, 104), 500); out.append(im)
    # Theater.
    im = fade((w, h), (92, 8, 18), (30, 2, 8)); d = ImageDraw.Draw(im)
    for q in range(0, w, 48): d.rectangle((q, 0, q + 18, h), fill=(118, 14, 26))
    im = im.filter(ImageFilter.GaussianBlur(9)); glow(im, (c, 640), 300, (250, 230, 180)); d = ImageDraw.Draw(im)
    d.ellipse((c - 220, 420, c + 220, 860), fill=(250, 236, 196)); d.polygon([(c - 26, 860), (c + 26, 860), (c + 10, 660), (c - 10, 660)], fill=(20, 8, 12)); d.ellipse((c - 24, 618, c + 24, 666), fill=(20, 8, 12))
    d.polygon([(c - 120, 700), (c, 640), (c + 120, 700)], fill=(20, 8, 12))
    text(d, (c, 170), "The Long", 150, (250, 230, 180), 300); text(d, (c, 310), "Thaw", 210, (250, 230, 180), 900)
    text(d, (c, 990), "A NEW MUSICAL", 78, (255, 255, 255), 800); text(d, (c, 1110), "“I forgot I was cold.”", 60, (250, 230, 180), 500); text(d, (c, 1240), "ORRERY THEATER", 62, (255, 255, 255), 900); out.append(im)
    # Knitted.
    im = Image.new("RGB", (w, h), (26, 74, 66)); d = ImageDraw.Draw(im); n = 24
    star = ["..#...#..", ".##.#.##.", "#..###..#", "...###...", ".#######.", "...###...", "#..###..#", ".##.#.##.", "..#...#.."]
    for gy in range(0, h // n + 1):
        for gx in range(0, w // n + 1):
            a, b = gy % 11 - 1, gx % 11 - 1  # a star of 9 x 9 in every 11 x 11
            on = star[a][b] == "#" if 0 <= a < 9 and 0 <= b < 9 else (a == -1 and gx % 2 == 0)
            col = (238, 230, 214) if on else (26, 74, 66)
            col = tuple(int(q * (0.93 + 0.1 * random.random())) for q in col); x, y = gx * n, gy * n
            d.polygon([(x, y), (x + n // 2, y + 9), (x + n // 2, y + n + 9), (x, y + n)], fill=col); d.polygon([(x + n, y), (x + n // 2, y + 9), (x + n // 2, y + n + 9), (x + n, y + n)], fill=tuple(int(q * 0.88) for q in col))
    d.rounded_rectangle((70, 430, w - 70, 900), 30, fill=(196, 44, 44)); text(d, (c, 560), "SOMEBODY", 116, (255, 246, 232), 900, width=w - 200); text(d, (c, 670), "KNIT YOU THIS", 84, (255, 246, 232), 800, width=w - 200)
    text(d, (c, 800), "Tansy Yarn Library", 56, (255, 214, 190), 600); out.append(im)
    # Soup.
    im = fade((w, h), (250, 200, 60), (244, 160, 36)); d = ImageDraw.Draw(im)
    d.ellipse((90, 560, w - 90, 720), fill=(255, 250, 240)); d.pieslice((90, 340, w - 90, 960), 0, 180, fill=(255, 250, 240)); d.ellipse((130, 580, w - 130, 700), fill=(196, 62, 28))
    for _ in range(26): x, y = random.uniform(210, w - 210), random.uniform(605, 672); d.ellipse((x - 14, y - 8, x + 14, y + 8), fill=random.choice([(250, 180, 60), (96, 140, 50), (236, 110, 40)]))
    d.rectangle((250, 930, w - 250, 970), fill=(255, 250, 240)); text(d, (c, 230), "SOUP.", 280, (150, 34, 20), 900, width=w - 90)
    text(d, (c, 420), "We won’t say more.", 62, (150, 34, 20), 500); text(d, (c, 1110), "Kettle & Rye", 104, (150, 34, 20), 900); text(d, (c, 1216), "Daily at noon, until it’s gone", 48, (150, 34, 20), 600); out.append(im)
    # Radio.
    im = Image.new("RGB", (w, h), (16, 18, 26)); d = ImageDraw.Draw(im)
    for r in range(330, 60, -14): d.ellipse((c - r, 690 - r, c + r, 690 + r), outline=(44, 48, 62) if r // 14 % 4 else (92, 98, 120), width=4)
    d.ellipse((c - 120, 570, c + 120, 810), fill=(64, 210, 196)); d.ellipse((c - 14, 676, c + 14, 704), fill=(16, 18, 26))
    text(d, (c, 160), "STILL UP?", 160, (255, 255, 255), 900, width=w - 90); text(d, (c, 280), "So are we.", 84, (64, 210, 196), 600)
    text(d, (c, 1130), "88.0 NIGHT OWL", 92, (255, 255, 255), 900, width=w - 90); text(d, (c, 1226), "Records and weather, midnight to six", 44, (150, 158, 180), 500, width=w - 90); out.append(im)
    return [a.resize(AD, Image.LANCZOS) for a in out]


def panel(name, draw, back=(0, 0, 0)):
    x, y, w, h = RECTS[name]
    im = Image.new("RGB", (w * 2, h * 2), back); draw(im, ImageDraw.Draw(im), w * 2, h * 2)
    sheet.paste(im.resize((w, h), Image.LANCZOS), (x, y))


BRIGHT = [(214, 60, 50), (240, 178, 44), (52, 132, 196), (110, 70, 160), (40, 150, 110), (236, 120, 150), (28, 36, 66), (240, 234, 220), (24, 24, 26), (230, 110, 40)]
TITLES = ["SCARF", "Stoop", "GUTTER", "Borough", "KNOT", "Dawdle", "HEARTH", "Orbit", "RIND", "Puddle", "SLEET", "Ledger", "FERRY", "Mosaic"]


def magazines(im, d, w, h):
    cw, ch = w // 12, h // 5
    for r in range(5):
        d.rectangle((0, r * ch + ch - 14, w, r * ch + ch), fill=(96, 98, 102))
        for q in range(12):
            x, y = q * cw + 5, r * ch + 6; bg = random.choice(BRIGHT); X, Y = x + cw - 10, y + ch - 22
            d.rectangle((x, y, X, Y), fill=bg); ink = (250, 246, 236) if sum(bg) < 450 else (30, 26, 26)
            col = random.choice(BRIGHT); m = (x + X) // 2
            if random.random() < 0.6:  # a portrait
                d.ellipse((m - 24, y + 56, m + 24, y + 112), fill=random.choice([(226, 178, 140), (150, 98, 66), (92, 58, 40), (242, 206, 176)])); d.pieslice((m - 48, y + 104, m + 48, y + 210), 180, 360, fill=col)
            else: d.rectangle((x + 14, y + 60, X - 14, y + 120), fill=col)
            text(d, (m, y + 26), random.choice(TITLES), 34, ink, 900, width=cw - 16)
            for k in range(3): d.line((x + 10, Y - 12 - k * 11, x + 10 + random.randint(30, 80), Y - 12 - k * 11), fill=ink, width=4)


def goods(im, d, w, h):
    for r in range(4):
        y1 = (r + 1) * h // 4 - 12; d.rectangle((0, y1, w, y1 + 12), fill=(110, 112, 116)); x = 4
        while x < w - 30:
            col = random.choice(BRIGHT); b = random.choice([26, 34, 48]); t = random.randint(70, 130)
            for _ in range(random.randint(2, 6)):
                if x + b > w: break
                if r % 2: d.rounded_rectangle((x, y1 - t, x + b, y1), 8, fill=col); d.rectangle((x + 3, y1 - t * 0.6, x + b - 3, y1 - t * 0.3), fill=(244, 240, 232))
                else: d.rounded_rectangle((x + 4, y1 - t * 0.75, x + b - 4, y1), 6, fill=col); d.rectangle((x + b // 2 - 5, y1 - t, x + b // 2 + 5, y1 - t * 0.7), fill=col); d.rectangle((x + 4, y1 - t * 0.5, x + b - 4, y1 - t * 0.2), fill=(250, 244, 230))
                x += b + 3


def notices(im, d, w, h):
    for q, (x, head) in enumerate(((8, "WORK PERMIT"), (264, "SIDEWALK SHED"))):
        d.rectangle((x, 8, x + 232, h - 8), fill=(244, 242, 232) if q else (246, 226, 120)); text(d, (x + 116, 46), head, 34, (30, 30, 34), 900, width=212)
        for k in range(9): d.line((x + 18, 90 + k * 22, x + 18 + random.randint(90, 196), 90 + k * 22), fill=(80, 80, 84), width=5)


def meter(im, d, w, h):
    d.rounded_rectangle((60, 40, w - 60, 280), 14, fill=(150, 178, 150)); text(d, (w / 2, 110), "PAY HERE", 62, (30, 48, 36), 800); text(d, (w / 2, 200), "2 HR LIMIT", 48, (30, 48, 36), 700)
    for r in range(4):
        for q in range(3): d.rounded_rectangle((70 + q * 76, 320 + r * 56, 132 + q * 76, 366 + r * 56), 9, fill=(206, 208, 204)); text(d, (101 + q * 76, 344 + r * 56), "123456789*0#"[r * 3 + q], 34, (30, 30, 30), 800)
    d.rounded_rectangle((330, 330, 450, 376), 9, fill=(48, 150, 84)); d.rounded_rectangle((330, 396, 450, 442), 9, fill=(190, 52, 44)); d.rounded_rectangle((330, 470, 450, 500), 6, fill=(16, 16, 18))
    d.rounded_rectangle((100, 600, w - 100, 720), 12, fill=(26, 28, 30)); d.rectangle((70, 560, w - 70, 580), fill=(240, 190, 50))


def compactor(im, d, w, h):
    text(d, (w / 2, 90), "LITTER", 110, (240, 244, 238), 900); d.rectangle((60, 170, w - 60, 330), fill=(240, 244, 238)); text(d, (w / 2, 250), "Pull. Drop. Done.", 58, (30, 80, 54), 800, width=w - 150); text(d, (w / 2, 420), "Powered by the sun, slowly", 38, (200, 220, 206), 500, width=w - 60)


def hand(im, d, w, h):
    o = (255, 255, 255); d.rounded_rectangle((82, 116, 176, 226), 26, fill=o)
    for k, t in enumerate((62, 34, 28, 50)): d.rounded_rectangle((82 + k * 25, t, 82 + k * 25 + 19, 160), 9, fill=o)
    d.line((172, 190, 212, 130), fill=o, width=22); d.ellipse((202, 118, 224, 140), fill=o)


def walker(im, d, w, h):
    o = (255, 255, 255); d.ellipse((120, 22, 160, 62), fill=o); d.line((134, 78, 122, 146), fill=o, width=34)
    for a in (((122, 146), (146, 184), (150, 236)), ((122, 146), (104, 192), (74, 232)), ((134, 82), (164, 116), (188, 130)), ((130, 82), (96, 108), (84, 142))): d.line(a, fill=o, width=17, joint="curve")


def city_map(im, d, w, h):
    d.rectangle((0, 0, w, 110), fill=(24, 74, 150)); text(d, (w / 2, 56), "Take a bike", 72, (255, 255, 255), 900)
    d.rectangle((18, 128, w - 18, 800), fill=(236, 232, 222)); d.polygon([(18, 128), (110, 128), (60, 500), (90, 800), (18, 800)], fill=(160, 200, 222))
    for q in range(-6, 14): d.line((q * 60, 128, q * 60 - 90, 800), fill=(255, 255, 255), width=9)
    for q in range(16): d.line((60, 140 + q * 44, w - 18, 160 + q * 44), fill=(255, 255, 255), width=5)
    d.polygon([(260, 200), (370, 206), (350, 420), (240, 412)], fill=(180, 212, 160))
    for _ in range(26): x, y = random.uniform(100, w - 50), random.uniform(160, 770); d.ellipse((x - 9, y - 9, x + 9, y + 9), fill=(24, 74, 150))
    d.ellipse((280, 470, 316, 506), fill=(214, 52, 44)); d.rectangle((0, 820, w, h), fill=(24, 74, 150)); text(d, (w / 2, 880), "Ice on the lane? Walk it.", 40, (255, 255, 255), 700, width=w - 40); text(d, (w / 2, 950), "Return to any dock", 38, (190, 214, 246), 500)


def menu(im, d, w, h):
    d.rectangle((12, 12, w - 12, h - 12), outline=(200, 170, 110), width=5); text(d, (w / 2, 70), "TODAY", 72, (250, 226, 170), 900); y = 150
    for a, b in (("Lentil soup", "7"), ("Grilled cheese", "9"), ("Pretzel", "5"), ("Dumplings", "8"), ("Cider, hot", "4"), ("Cocoa", "5"), ("Coffee", "3"), ("Cookie", "3")):
        text(d, (40, y), a, 44, (244, 240, 230), 600, "lm"); text(d, (w - 40, y), b, 44, (250, 206, 110), 800, "rm"); y += 74


def parking(im, d, w, h):
    d.rounded_rectangle((10, 10, w - 10, h - 10), 30, outline=(250, 250, 250), width=12); text(d, (w / 2, h / 2 - 30), "P", 300, (250, 250, 250), 900); text(d, (w / 2, h - 60), "Pay at meter", 52, (250, 250, 250), 700)


def subway(im, d, w, h):
    d.rectangle((0, 22, w, 32), fill=(250, 250, 250)); text(d, (40, h / 2 + 16), "Subway", 150, (250, 250, 250), 800, "lm")
    for k, (col, ch) in enumerate((((0, 98, 170), "◆"), ((230, 74, 40), ""), ((40, 150, 70), ""))): d.ellipse((900 + k * 190, 70, 1060 + k * 190, 230), fill=col)


def tablet(im, d, w, h):
    d.rounded_rectangle((8, 8, w - 8, h - 8), 16, fill=(18, 40, 60)); text(d, (w / 2, 80), "Free Wi-Fi", 40, (240, 250, 255), 800); text(d, (w / 2, 150), "Calls", 38, (150, 214, 240), 600); d.ellipse((w / 2 - 44, 210, w / 2 + 44, 298), fill=(214, 60, 50)); text(d, (w / 2, 254), "Help", 32, (255, 255, 255), 800)


os.makedirs(OUT, exist_ok=True)
sheet = Image.new("RGB", (S, S))
for k, a in enumerate(ads()): sheet.paste(a, (k % 4 * AD[0], k // 4 * AD[1]))
panel("magazines", magazines, (40, 40, 44)); panel("goods", goods, (52, 44, 38)); panel("notices", notices, (30, 60, 40)); panel("meter", meter, (96, 104, 108)); panel("compactor", compactor, (32, 84, 58))
panel("fascia", lambda im, d, w, h: text(d, (w / 2, h / 2), "NEWS  ·  CANDY  ·  HOT COFFEE  ·  UMBRELLAS", 104, (250, 240, 206), 900, width=w - 60), (22, 74, 46))
panel("stencil", lambda im, d, w, h: text(d, (w / 2, h / 2), "POST NO BILLS", 150, (255, 255, 255), 900, width=w - 30))
for n, f, b in (("hand", hand, 0), ("walker", walker, 0), ("map", city_map, (24, 74, 150)), ("menu", menu, (34, 30, 28)), ("parking", parking, (22, 74, 160)), ("subway", subway, (14, 14, 16)), ("tablet", tablet, (10, 10, 12))): panel(n, f, b or (0, 0, 0))
sheet.save("/tmp/props_art.png")
for size, q in ((2048, 80), (1024, 74)):
    small = f"/tmp/props_art_{size}.png"; sheet.resize((size, size), Image.LANCZOS).save(small)
    subprocess.run(["cwebp", "-quiet", "-q", str(q), "-m", "6", "-sharp_yuv", small, "-o", f"{OUT}/props_art_{size}.webp"], check=True)
for name in ("sign_names", "street_glyphs", "street_names"):
    subprocess.run(["cwebp", "-quiet", "-lossless", "-exact", "-m", "6", "-z", "9", f"{ROOT}/assets/signs/{name}.png", "-o", f"{OUT}/{name}.webp"], check=True)
