#!/usr/bin/env python3
"""Everything printed, painted or laid in mosaic in the winter game's subway: a picture for each line (web/public/subway/signs.webp, signs_q.webp).

    uv run --with pillow python tools/winter/subway_signs.py OVERPASS.ttf CINZEL.ttf [OUTDIR]

Both fonts are under the SIL Open Font License (github.com/google/fonts, ofl/overpass and ofl/cinzel). Station names and the line's number
and color are facts; the map, the posters and the cards are drawn here and advertise nothing that exists outside the game.
The rectangles are repeated in web/shaders/subway.wgsl (SIGN_*), the names' order in web/blood/subway.blood (NAMES).
"""
import math, os, random, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
S = 2048
# Each line's stops, then those only passed; its map: where the stops are (x east, z south, in meters from Times Square's middle), the bends on
# the way (after which stop), and which names go to the left.
LINES = {
    "2": dict(file="signs.webp", color=(200, 34, 44), ink=(255, 255, 255), title="Downtown and Harlem", ends=("Harlem–125 St", "Wall St"), heads=("HARLEM-125 ST", "WALL ST"), numbers=("2417", "2426"),
        stops=["Wall St", "Chambers St", "14 St", "23 St", "34 St–Penn Station", "Times Sq–42 St", "59 St–Columbus Circle", "72 St", "96 St", "116 St", "125 St"],
        passed=["Fulton St", "Canal St", "18 St", "28 St", "50 St", "66 St", "86 St", "110 St"],
        spots=[(-1992, 5683), (-2006, 4722), (-1241, 2240), (-857, 1546), (-469, 847), (-168, 301), (301, -1138), (298, -2271), (1112, -3989), (3027, -4897), (3376, -5525)],
        bends={8: [(2310, -4760)]}, left=(7, 8, 9, 10), change=(5, "Q")),
    "Q": dict(file="signs_q.webp", color=(250, 202, 22), ink=(22, 22, 26), title="Broadway and Second Av", ends=("96 St", "Canal St"), heads=("96 ST", "CANAL ST"), numbers=("3104", "3131"),
        stops=["Canal St", "14 St–Union Sq", "34 St–Herald Sq", "Times Sq–42 St", "57 St–7 Av", "Lexington Av–63 St", "72 St", "86 St", "96 St"],
        passed=["Prince St", "23 St", "49 St"],
        spots=[(-1390, 4272), (-428, 2472), (-207, 936), (-106, 370), (409, -740), (1636, -736), (2285, -1199), (2845, -2209), (3236, -2923)],
        bends={4: [(560, -1070), (850, -1170)], 5: [(1940, -570)]}, left=(3, 4), low=5, change=(3, "2")),
}
L = LINES["2"]
MOSAIC = {"34 St–Penn Station": "PENNSYLVANIA STATION", "Times Sq–42 St": "TIMES SQUARE", "59 St–Columbus Circle": "COLUMBUS CIRCLE", "Wall St": "WALL STREET", "Chambers St": "CHAMBERS STREET", "14 St": "14TH STREET", "23 St": "23RD STREET", "72 St": "72ND STREET", "23 St": "23RD STREET", "14 St–Union Sq": "UNION SQUARE", "34 St–Herald Sq": "HERALD SQUARE", "57 St–7 Av": "57TH STREET", "Lexington Av–63 St": "LEXINGTON AVENUE", "Canal St": "CANAL STREET", "Prince St": "PRINCE STREET"}
RED, NAVY, CREAM, INK = (200, 34, 44), (24, 38, 66), (246, 240, 226), (22, 22, 26)
im = Image.new("RGB", (S, S), (0, 0, 0))
d = ImageDraw.Draw(im)
random.seed(125)


def font(which, size, weight):
    f = ImageFont.truetype(sys.argv[which], size)
    f.set_variation_by_axes([weight])
    return f


def text(xy, s, size, fill, weight=700, anchor="mm", width=None, which=1, to=None):
    while width and font(which, size, weight).getlength(s) > width: size -= 1
    (to or d).text(xy, s, font=font(which, size, weight), fill=fill, anchor=anchor)
    return size


def bullet(x, y, r, to=None, label=None):
    label = label or next(k for k in LINES if LINES[k] is L)
    (to or d).ellipse((x - r, y - r, x + r, y + r), fill=LINES[label]["color"])
    text((x, y + r * 0.10), label, int(r * 1.55), LINES[label]["ink"], 800, to=to)


def names():
    for k, s in enumerate(L["stops"] + L["passed"]):
        x, y = (k % 4) * 512, (k // 4) * 80
        m = MOSAIC.get(s, s.upper().replace(" ST", " STREET") if not s[0].isdigit() else s.replace(" St", "TH STREET"))
        text((x + 256, y + 42), m, 58, (255, 255, 255), 800, width=440, which=2)
        d.rectangle((x, 480 + y, x + 511, 559 + y), fill=(12, 12, 14))
        d.rectangle((x, 480 + y + 5, x + 511, 480 + y + 7), fill=(235, 235, 235))
        text((x + 256, 480 + y + 48), s, 50, (250, 250, 250), 700, width=476)


def strip():
    """The route over the car's windows; the shader puts the lights in."""
    y = 960
    d.rectangle((0, y, S, y + 127), fill=(236, 237, 236))
    d.rectangle((60, y + 88, S - 60, y + 97), fill=L["color"])
    for k, s in enumerate(L["stops"]):
        x = (k + 0.5) * S / len(L["stops"])
        parts = s.split("–")
        for j, p in enumerate(parts):
            text((x, y + 40 + (j - (len(parts) - 1) / 2) * 27), p, 27, INK, 700, width=178)
        d.ellipse((x - 15, y + 77, x + 15, y + 107), fill=(255, 255, 255), outline=INK, width=4)
    bullet(26, y + 92, 22)
    bullet(S - 26, y + 92, 22)


def signs():
    # Over the ends of the passage at Times Square (the red line's picture has both).
    for k, (b, a) in enumerate([("Q", "Broadway, Second Av"), ("2", "Seventh Av, Harlem")]):
        x, y = k * 1024, 880
        d.rectangle((x, y, x + 1023, y + 79), fill=(12, 12, 14))
        d.rectangle((x, y + 4, x + 1023, y + 6), fill=(235, 235, 235))
        bullet(x + 52, y + 43, 31, label=b)
        text((x + 104, y + 46), a, 52, (250, 250, 250), 700, "lm", 780)
        d.line((x + 920, y + 43, x + 990, y + 43), fill=(250, 250, 250), width=8)
        d.polygon([(x + 1004, y + 43), (x + 974, y + 22), (x + 974, y + 64)], fill=(250, 250, 250))
    for k, (a, b) in enumerate([("Uptown", L["ends"][0]), ("Downtown", L["ends"][1])]):
        x, y = k * 1024, 1088
        d.rectangle((x, y, x + 1023, y + 127), fill=(12, 12, 14))
        d.rectangle((x, y + 8, x + 1023, y + 11), fill=(235, 235, 235))
        bullet(x + 78, y + 70, 44)
        text((x + 146, y + 74), a, 66, (250, 250, 250), 800, "lm")
        text((x + 1000, y + 76), b, 52, (250, 250, 250), 600, "rm")
    y = 1216
    d.rectangle((0, y, 383, y + 127), fill=(178, 28, 36))
    text((150, y + 68), "Exit", 84, (255, 255, 255), 800)
    # An arrow up some steps.
    d.line((262, y + 104, 290, y + 104, 290, y + 80, 318, y + 80, 318, y + 56, 346, y + 56), fill=(255, 255, 255), width=8)
    d.line((266, y + 66, 306, y + 26), fill=(255, 255, 255), width=9)
    d.polygon([(318, y + 14), (314, y + 44), (288, y + 18)], fill=(255, 255, 255))
    d.rectangle((384, y, 511, y + 127), fill=(12, 12, 14))
    bullet(448, y + 64, 58)
    d.rectangle((512, y, 767, y + 127), fill=(20, 44, 70))
    text((640, y + 46), "TAP", 66, (120, 235, 190), 800)
    text((640, y + 98), "phone or card", 28, (220, 235, 240), 600)
    d.rectangle((768, y, 1023, y + 127), fill=(240, 240, 238))
    text((896, y + 38), "Do not lean", 38, INK, 800)
    text((896, y + 74), "on the door", 32, INK, 700)
    text((896, y + 106), "it opens", 24, (110, 110, 116), 600)
    for k, s in enumerate(L["heads"]):
        d.rectangle((1024, y + k * 64, 1535, y + k * 64 + 63), fill=(8, 8, 8))
        text((1280, y + k * 64 + 36), s, 50, (255, 176, 60), 700, width=480)
        d.rectangle((1536, y + k * 64, 1791, y + k * 64 + 63), fill=(186, 190, 194))
        text((1664, y + k * 64 + 36), L["numbers"][k], 50, INK, 800)
    d.rectangle((1792, y, 2047, y + 127), fill=(12, 12, 14))
    text((1920, y + 40), "Please hold on", 32, (250, 250, 250), 700)
    text((1920, y + 86), "Winter is slippery", 25, (170, 190, 215), 600)


def flake(x, y, r, fill, width=3, to=None):
    for k in range(6):
        a = k * math.pi / 3 + 0.2
        ex, ey = x + r * math.cos(a), y + r * math.sin(a)
        (to or d).line((x, y, ex, ey), fill=fill, width=width)
        for s in (-1, 1):
            b = a + s * 0.8
            mx, my = x + r * 0.6 * math.cos(a), y + r * 0.6 * math.sin(a)
            (to or d).line((mx, my, mx + r * 0.3 * math.cos(b), my + r * 0.3 * math.sin(b)), fill=fill, width=width)


def map_():
    """The line on the island, by where things really are; north a little to the right, as the island lies."""
    x0, y0, w, h = 0, 1344, 512, 576
    p = Image.new("RGB", (w * 2, h * 2), (206, 222, 232))
    q = ImageDraw.Draw(p)
    # Turned so that the avenues run up the sheet: (x east, z south) in meters from Times Square.
    c, s = 0.8746, 0.4848
    def at(x, z):
        u, v = x * c + z * s, -x * s + z * c
        return (330 + u * 0.115, 660 + v * 0.071)
    shore = [(-2500, 6050), (-2750, 5300), (-2560, 4300), (-2300, 2900), (-2050, 1500), (-1500, 200), (-900, -900), (0, -2500), (1000, -4300), (1700, -5700), (2500, -9600), (4300, -9600), (4150, -6300), (4350, -5300), (3800, -4000), (2900, -2500), (2200, -900), (1450, 700), (900, 2100), (850, 3400), (700, 4300), (-600, 4700), (-1500, 5600)]
    q.polygon([at(*a) for a in shore], fill=(248, 244, 232))
    q.polygon([at(*a) for a in [(330, -1130), (1090, -720), (3070, -4300), (2310, -4720)]], fill=(204, 224, 196))
    a = at(1700, -2750)
    text(a, "Central", 30, (96, 130, 92), 700, to=q)
    text((a[0], a[1] + 32), "Park", 30, (96, 130, 92), 700, to=q)
    line = [at(*a) for a in L["spots"]]
    way = []
    for k, a in enumerate(line): way += [a] + [at(*b) for b in L["bends"].get(k, [])]
    if L is LINES["Q"]: q.line(way, fill=INK, width=21, joint="curve")
    q.line(way, fill=L["color"], width=17, joint="curve")
    for k, (x, y) in enumerate(line):
        q.ellipse((x - 14, y - 14, x + 14, y + 14), fill=(255, 255, 255), outline=INK, width=5)
        right = k not in L["left"]
        name = L["stops"][k]
        text((x + 28 if right else x - 28, y + (44 if k == L.get("low") else 2)), name, 34, INK, 700, "lm" if right else "rm", to=q)
        if k == L["change"][0]: bullet(x + (-40 if right else 40), y, 20, q, L["change"][1])
    q.rectangle((0, 0, w * 2, 96), fill=NAVY)
    bullet(62, 49, 34, q)
    text((116, 53), L["title"], 50, CREAM, 800, "lm", 800, to=q)
    flake(960, 48, 28, CREAM, 4, q)
    text((w * 2 - 24, h * 2 - 30), "Not every bend is shown. Neither is every pigeon.", 25, (90, 110, 130), 600, "rm", to=q)
    im.paste(p.resize((w, h), Image.LANCZOS), (x0, y0))


def poster(k, back, draw):
    p = Image.new("RGB", (768, 1152), back)
    draw(ImageDraw.Draw(p))
    im.paste(p.resize((384, 576), Image.LANCZOS), (512 + k * 384, 1344))


def posters():
    def show(q):
        for r, c in ((520, (40, 34, 74)), (400, (62, 48, 100)), (280, (96, 70, 130))): q.ellipse((384 - r, 470 - r, 384 + r, 470 + r), fill=c)
        for k in range(5):  # five dancers in a row, mid-kick
            x = 144 + k * 120
            q.ellipse((x - 17, 414, x + 17, 448), fill=(240, 205, 180))
            q.polygon([(x - 16, 452), (x + 16, 452), (x + 42, 560), (x - 42, 560)], fill=(236, 240, 250))
            q.line((x - 8, 556, x - 12, 690), fill=(240, 205, 180), width=13)
            q.line((x + 8, 556, x + 72, 470), fill=(240, 205, 180), width=13)
        q.rectangle((0, 694, 768, 702), fill=(236, 190, 96))
        text((384, 810), "FIRST SNOW", 104, (250, 240, 214), 800, width=690, which=2, to=q)
        text((384, 900), "danced by the Frostlarks", 44, (236, 190, 96), 600, to=q)
        text((384, 1040), "The Merriwick, Sixth Avenue at 51st", 36, (220, 214, 236), 600, to=q)
        for _ in range(60): x, y, r = random.random() * 768, random.random() * 640, random.uniform(2, 6); q.ellipse((x - r, y - r, x + r, y + r), fill=(250, 250, 255))
    def rink(q):
        q.polygon([(0, 640), (768, 520), (768, 1152), (0, 1152)], fill=(222, 236, 244))
        q.arc((120, 560, 660, 900), 10, 300, fill=(130, 172, 198), width=7)
        q.arc((200, 640, 560, 850), 40, 330, fill=(130, 172, 198), width=5)
        q.line((330, 560, 420, 700), fill=NAVY, width=36); q.line((420, 700, 560, 690), fill=NAVY, width=30); q.line((420, 700, 470, 800), fill=NAVY, width=30)
        q.ellipse((280, 486, 350, 556), fill=(240, 205, 180)); q.pieslice((272, 470, 358, 560), 180, 360, fill=RED)
        q.line((340, 580, 210, 520), fill=NAVY, width=22); q.line((352, 590, 480, 540), fill=NAVY, width=22)
        text((384, 130), "Fall down.", 124, (255, 255, 255), 800, to=q); text((384, 270), "Get up. Repeat.", 90, (255, 255, 255), 800, width=700, to=q)
        text((384, 1060), "Skating. In the park, all winter.", 42, NAVY, 700, to=q)
    def cocoa(q):
        q.rounded_rectangle((210, 520, 520, 880), 40, fill=CREAM); q.arc((470, 580, 640, 790), -90, 90, fill=CREAM, width=34)
        q.ellipse((210, 480, 520, 560), fill=(86, 48, 32)); q.ellipse((300, 490, 372, 530), fill=(255, 250, 244)); q.ellipse((370, 506, 430, 540), fill=(255, 250, 244))
        for k in range(3): q.line([(290 + k * 75 + 20 * math.sin(t / 3.0 + k), 460 - t * 12) for t in range(18)], fill=(246, 214, 190), width=9)
        text((384, 160), "Hot.", 190, CREAM, 800, to=q)
        text((384, 1000), "Cocoa. You know where.", 50, CREAM, 700, to=q)
    def snow(q):
        flake(384, 420, 250, (255, 255, 255), 16, q)
        text((384, 800), "If you see snow,", 78, (255, 255, 255), 800, to=q); text((384, 910), "say wow.", 124, (255, 220, 120), 800, to=q)
        text((384, 1060), "Tell a stranger. They've seen it too.", 36, (215, 232, 246), 600, to=q)
    poster(0, (28, 24, 56), show); poster(1, (70, 132, 176), rink); poster(2, (158, 44, 38), cocoa); poster(3, (30, 84, 130), snow)


def cards():
    """Over the car's windows."""
    for k, (back, ink, a, b) in enumerate([((250, 206, 92), INK, "Lost a mitten?", "So has everyone. Look down."), ((38, 92, 74), CREAM, "Read a book.", "It has no notifications."), ((240, 236, 226), (150, 40, 44), "Soup.", "Eleven kinds, one spoon."), ((52, 60, 110), (238, 240, 252), "Learn to ice skate", "in four easy falls.")]):
        x, y = k * 512, 1920
        d.rectangle((x, y, x + 511, y + 127), fill=back)
        text((x + 256, y + 48), a, 60, ink, 800, width=480); text((x + 256, y + 100), b, 32, ink, 600, width=480)


folder = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "web/public/subway")
for L in LINES.values():
    random.seed(125)
    d.rectangle((0, 0, S, S), fill=(0, 0, 0))
    names(); strip(); signs(); map_(); posters(); cards()
    out = os.path.join(folder, L["file"])
    im.save(out, quality=82, method=6)
    print(out, os.path.getsize(out))
