"""Draws the chat smileys of ChatExtras.lua: yellow faces with bold black features, two files per smiley.

usage: python -I Art/Smileys/make_smileys.py Art/Smileys [preview.png]   (needs Pillow; run from the addon root)
Every face is drawn on a 32-unit grid at 8x (256 px) and box-filtered down, so edges land on whole pixels:
Smiley-<key>.tga 64x64 (big on screen: picker, bubbles, big UI) and Smiley-<key>-32.tga 32x32 (small on screen:
the client scales a texture without mip levels, so a 64 px file drawn at 16 px loses its eyes and mouth).
History 2026-12-05: gold faces with thin lines, then a 64 px set with gloss and eye sparkles, both hard to read in a
12-point chat; this set has no gloss, flat colour, a dark rim and features of at least 2.5 px at 32.
Hands (11 gestures, HANDS): a first set with black edges was not recognizable for the user, the second set follows
the user's sample of system emoji: yellow to orange gradient, thin orange edges and creases, no black outline.
The keys must match SMILEYS in ChatExtras.lua.
"""
import sys, os
import math
from collections import deque
from PIL import Image, ImageDraw

K = 8
BIG = 32 * K
INK = (18, 10, 4, 255)
RIM = (40, 22, 6, 255)
RED = (230, 30, 44, 255)
BLUE = (60, 150, 255, 255)
WHITE = (255, 255, 255, 255)


def U(*v):
    return tuple(int(round(x * K)) for x in v)


def face(top=(255, 226, 60), bottom=(244, 168, 18)):
    im = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    px = im.load()
    c, r = BIG / 2, 15.6 * K
    for y in range(BIG):
        t = y / BIG
        col = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(BIG):
            if math.hypot(x + 0.5 - c, y + 0.5 - c) <= r:
                px[x, y] = col
    d = ImageDraw.Draw(im)
    d.ellipse(U(16 - 15.6, 16 - 15.6, 16 + 15.6, 16 + 15.6), outline=RIM, width=int(1.6 * K))
    return im, d


def eyes(d, y0=8, y1=15, left=True, right=True):
    for x0, on in ((8.5, left), (18.5, right)):
        if on:
            d.ellipse(U(x0, y0, x0 + 5, y1 + 0.5), fill=INK)


def arc(d, box, a, b, w=3):
    d.arc(U(*box), a, b, fill=INK, width=int(w * K))


def line(d, pts, w=3, fill=INK):
    d.line(U(*pts), fill=fill, width=int(w * K), joint="curve")
    # round caps
    r = w * K / 2
    for i in (0, len(pts) - 2):
        x, y = pts[i] * K, pts[i + 1] * K
        d.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def smile(d, box=(7, 7, 25, 25)):
    arc(d, box, 30, 150)


def sad(d):
    arc(d, (9, 20, 23, 32), 210, 330)


def heart(d, cx, cy, s, fill):
    d.ellipse(U(cx - s, cy - s * 0.75, cx, cy + s * 0.25), fill=fill)
    d.ellipse(U(cx, cy - s * 0.75, cx + s, cy + s * 0.25), fill=fill)
    d.polygon([U(cx - s * 0.97, cy - s * 0.12), U(cx + s * 0.97, cy - s * 0.12), U(cx, cy + s * 1.05)], fill=fill)


def open_mouth(d, box=(6, 12, 26, 28), teeth=True, tongue=False):
    d.chord(U(*box), 0, 180, fill=INK)
    mid = (box[1] + box[3]) / 2
    if teeth:
        d.rectangle(U(box[0] + 2.5, mid + 0.6, box[2] - 2.5, mid + 3.6), fill=WHITE)
    if tongue:
        d.ellipse(U(12, mid + 2.5, 20, box[3] - 0.5), fill=RED)


# Hands are drawn like the emoji of Windows and Apple (user's sample, 2026-12-05): no black outline, a yellow to
# orange gradient from top to bottom, a thin dark orange edge that also draws the creases between fingers.
SKIN = (255, 222, 80, 255)      # a fill name: its gradient is in TONES
SKIN2 = (250, 190, 90, 255)     # the second hand of the handshake and of the clap
GREEN = (50, 200, 70, 255)
CUFF = (90, 150, 255, 255)
CLEAR = (0, 0, 0, 0)
EDGE = (196, 100, 8, 255)
GROW = 1.1   # the edge of a hand part, in grid units
SKIN_DOWN = (255, 222, 81, 255)  # SKIN with its gradient upside down, for a picture flipped after drawing
TONES = {SKIN: ((255, 226, 86), (246, 148, 20)), SKIN2: ((246, 186, 96), (206, 106, 22)),
         SKIN_DOWN: ((246, 148, 20), (255, 226, 86))}
_gradients = {}


def gradient(fill):
    if fill not in _gradients:
        top, bottom = TONES.get(fill, (fill[:3], fill[:3]))
        im = Image.new("RGBA", (BIG, BIG))
        px = im.load()
        for y in range(BIG):
            t = y / (BIG - 1)
            col = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
            for x in range(BIG):
                px[x, y] = col
        _gradients[fill] = im
    return _gradients[fill]


def edge_of(fill):
    return EDGE if fill in TONES else tuple(int(c * 0.6) for c in fill[:3]) + (255,)


def part(d, kind, *a, fill=SKIN, grow=GROW):
    """A hand part: its edge first, then its gradient fill. Parts drawn later lie over earlier ones, so the edge of
    a finger on top of another one stays as a crease between them."""
    im = d._image
    for paint, g in ((edge_of(fill), grow), (None, 0)):
        mask = Image.new("L", im.size, 0)
        md = ImageDraw.Draw(mask)
        if kind == "cap":       # a capsule: a thick line with round ends
            x0, y0, x1, y1, w = a
            line(md, (x0, y0, x1, y1), w + 2 * g, 255)
        elif kind == "rr":
            x0, y0, x1, y1, r = a
            md.rounded_rectangle(U(x0 - g, y0 - g, x1 + g, y1 + g), int((r + g) * K), fill=255)
        elif kind == "el":
            x0, y0, x1, y1 = a
            md.ellipse(U(x0 - g, y0 - g, x1 + g, y1 + g), fill=255)
        im.paste(paint or gradient(fill), (0, 0), mask)


def crease(d, pts, w=1.3):
    line(d, pts, w, EDGE)


def mark(d, pts):
    """A short light stroke with a thin edge (motion, shine): seen on a dark chat and on a light window."""
    line(d, pts, 3.2, EDGE)
    line(d, pts, 1.8, (255, 250, 220, 255))


def layer():
    im = Image.new("RGBA", (BIG, BIG), CLEAR)
    return im, ImageDraw.Draw(im)


def turned(im, angle, dx=0, dy=0, cy=0.6):
    out = Image.new("RGBA", (BIG, BIG), CLEAR)
    out.alpha_composite(im.rotate(angle, Image.BICUBIC, center=(BIG / 2, BIG * cy), translate=(dx * K, dy * K)))
    return out


# The hand fills the square, few parts, fingers at least 4 units wide, and one feature that tells the gesture (the
# thumb, the ring, the V, the fan of fingers) a bit bigger than in an emoji font.
def open_hand(d, fill=SKIN, thumb=True):
    """Palm towards the viewer, fingers fanned out; x 2..28, y 1..31."""
    if thumb:
        part(d, "cap", 11, 24, 4, 15.5, 5.2, fill=fill)
    for (bx, by), (tx, ty) in (((11.5, 18), (6.5, 5.5)), ((15.2, 17), (12.8, 2)), ((18.8, 17), (20.5, 2.5)),
                               ((22.2, 18.5), (27, 8.5))):
        part(d, "cap", bx, by, tx, ty, 4.2, fill=fill)
    part(d, "rr", 8.5, 14.5, 25.5, 30.5, 6, fill=fill)


def thumbs_up(fill=SKIN):
    im, d = layer()
    part(d, "rr", 5, 13.5, 20, 31, 5, fill=fill)                  # the fist
    for y in (15.8, 20.6, 25.4):                                  # its curled fingers, to the right
        part(d, "cap", 15, y, 26.5, y, 4.8, fill=fill)
    part(d, "rr", 16, 26.8, 25.5, 31, 2.1, fill=fill)             # the little finger
    part(d, "cap", 10.5, 16, 12.5, 3.5, 7.6, fill=fill)           # the thumb, up
    return im


def handshake():
    """Two arms from the bottom corners (blue and red cuffs) meet at the top; the hands clasp there."""
    im, d = layer()
    part(d, "cap", 27, 29, 19, 15, 7.5, fill=SKIN2)
    part(d, "cap", 5, 29, 13, 15, 7.5)
    part(d, "cap", 29.5, 33, 26, 27.5, 8, fill=RED)
    part(d, "cap", 2.5, 33, 6, 27.5, 8, fill=CUFF)
    part(d, "rr", 13, 5, 28, 18, 5, fill=SKIN2)           # the right hand, under
    part(d, "rr", 5, 7.5, 18, 20, 5)                      # the left hand, over it
    for y in (8.5, 12.3, 16.1):                           # its fingers wrap round the back of the right hand
        part(d, "cap", 15, y, 25, y + 0.5, 3.4)
    part(d, "cap", 15, 6, 8.5, 7.5, 3.8, fill=SKIN2)      # the right thumb on top of the left hand
    return im


def mitten(d, fill, thumb_left):
    """A hand seen from the side: palm and fingers in one, the thumb sticking out; upright, x 10..22."""
    part(d, "cap", 16, 27, 16, 6, 8.5, fill=fill)
    if thumb_left:
        part(d, "cap", 13, 21, 9.5, 15.5, 4, fill=fill)
    else:
        part(d, "cap", 19, 21, 22.5, 15.5, 4, fill=fill)


def draw_hand(key):
    if key == "like":
        return thumbs_up()
    if key == "dislike":
        return thumbs_up(SKIN_DOWN).transpose(Image.FLIP_TOP_BOTTOM)
    if key == "handshake":
        return handshake()
    if key == "wave":
        hand, d = layer()
        open_hand(d)
        im = turned(hand, 16, 1, 0.5)
        d = ImageDraw.Draw(im)
        for pts in ((26.5, 1.5, 30, 5.5), (28, 10, 31, 11.5), (1.5, 19, 2.5, 24), (3.5, 26, 6, 29.5)):
            mark(d, pts)
        return im
    if key == "clap":
        left, d = layer()
        mitten(d, SKIN2, True)
        right, d = layer()
        mitten(d, SKIN, False)
        im = turned(left, -12, -8, 2, 0.85)
        im.alpha_composite(turned(right, 12, 8, 2, 0.85))
        d = ImageDraw.Draw(im)
        for pts in ((16, 0.8, 16, 4.5), (10.5, 2.5, 12.2, 5.5), (21.5, 2.5, 19.8, 5.5)):
            mark(d, pts)
        return im
    if key == "ok":
        im, d = layer()
        for (bx, by), (tx, ty) in (((19, 18), (17.5, 4)), ((22.8, 18), (23, 3)), ((26, 19), (28.5, 7.5))):
            part(d, "cap", bx, by, tx, ty, 4.2)
        part(d, "rr", 13, 15.5, 29, 31, 6)
        part(d, "el", 2.5, 8.5, 17.5, 23.5)           # the ring of the thumb and the index finger
        d.ellipse(U(6.5, 12.5, 13.5, 19.5), fill=EDGE)
        d.ellipse(U(8, 14, 12, 18), fill=CLEAR)
        return im
    if key == "victory":
        im, d = layer()
        part(d, "cap", 13, 18, 7, 3, 5)
        part(d, "cap", 19, 18, 25, 3, 5)
        part(d, "rr", 8, 16, 24, 31, 6)
        part(d, "cap", 9, 24.5, 19.5, 21.5, 4.6)
        return im
    if key == "pray":
        im, d = layer()
        part(d, "cap", 15.2, 6, 9.5, 27, 8.5)
        part(d, "cap", 16.8, 6, 22.5, 27, 8.5)
        crease(d, (16, 3.5, 16, 26))
        for pts in ((4, 5, 7, 8.5), (28, 5, 25, 8.5), (2, 13, 5.5, 13.5), (30, 13, 26.5, 13.5)):
            mark(d, pts)
        return im
    if key == "muscle":
        im, d = layer()
        part(d, "cap", 3, 26.5, 23, 26.5, 7.5)        # the upper arm, along the bottom
        part(d, "cap", 23, 26.5, 21.5, 12, 7.5)       # the forearm, up on the right
        part(d, "el", 5, 13, 21, 28)                  # the biceps, a lump on top of the arm
        part(d, "el", 13, 1.5, 28.5, 15.5)            # the fist on top
        for y in (6, 10.5):                           # its fingers turned to the left
            part(d, "cap", 12.5, y, 18.5, y, 4.2)       # between its fingers
        mark(d, (9, 18.5, 12.5, 16.5))
        return im
    if key == "salute":
        im, d = face()
        eyes(d, 13, 19); smile(d, (8, 12, 24, 28))
        part(d, "cap", 1.5, 31, 4, 18, 6)             # the forearm, up from the bottom left
        for k, length in ((-1.5, 15.5), (0, 18), (1.5, 18), (3, 16)):
            # four fingers side by side from the palm at the left brow up to the right; (0.75, -0.66) along them
            x0, y0 = 5 + 0.66 * k * 2.4, 15 + 0.75 * k * 2.4
            part(d, "cap", x0, y0, x0 + 0.75 * length, y0 - 0.66 * length, 3.4)
        part(d, "el", 1.5, 11, 10.5, 20)              # the palm
        return im
    if key == "facepalm":
        im, d = face()
        d.ellipse(U(21.5, 13.5, 26.5, 20.5), fill=INK)  # the one eye the hand does not cover
        line(d, (12, 25.5, 22, 24.5), 3)
        part(d, "cap", 2, 32, 7, 20, 6.5)              # the wrist, from the bottom left
        for (bx, by), (tx, ty) in (((7.5, 12), (4.5, 1.5)), ((10.5, 11), (10, 0.5)), ((13.5, 11.5), (16, 1)),
                                   ((15.5, 13.5), (21.5, 5.5))):
            part(d, "cap", bx, by, tx, ty, 4)
        part(d, "el", 3, 9, 18, 22)
        part(d, "cap", 15, 17, 21, 13, 3.8)            # the thumb towards the open eye
        return im
    return None


HANDS = ("like", "dislike", "ok", "victory", "wave", "clap", "pray", "muscle", "salute", "facepalm", "handshake")
FACES1 = ("joy", "rofl", "unamused", "yum", "hug", "kiss", "hearteyes", "hearts", "cry", "sick", "nauseated", "vomit")
FACES2 = ("sneeze", "spiral", "dizzy", "zany", "angel", "clown", "poop", "skull", "skullbones", "ghost")
HANDS2 = ("point", "callme", "horns", "write", "fingerheart", "crossed")
CLASSIC1 = ("smile", "grin", "laugh", "sad", "wink", "tongue", "surprised", "neutral", "confused", "heart", "cool", "angry")
CLASSIC2 = ("devil", "happy", "shocked")
SHEETS = [
    ("hands_sheet.png", 4, 3, HANDS, "global"),
    ("faces1_sheet.png", 4, 3, FACES1, "flood"),
    ("faces2_sheet.png", 4, 3, FACES2, "flood"),
    ("hands2_sheet.png", 3, 2, HANDS2, "global"),
    ("classic1_sheet.png", 4, 3, CLASSIC1, "flood"),
    ("classic2_sheet.png", 3, 2, CLASSIC2, "flood_green"),
]
SHEET_MAP = {
    key: (fname, cols, rows, idx, mode)
    for fname, cols, rows, group, mode in SHEETS
    for idx, key in enumerate(group)
}
_sheets = {}


def load_sheet(fname):
    if fname not in _sheets:
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), fname)
        _sheets[fname] = Image.open(path).convert("RGBA") if os.path.exists(path) else False
    return _sheets[fname] or None


def extract_from_sheet(sheet, idx, cols, rows, mode="global"):
    col, row = idx % cols, idx // cols
    cw, ch = sheet.width / float(cols), sheet.height / float(rows)
    pad_crop = 4
    cell = sheet.crop((
        int(round(col * cw)) + pad_crop,
        int(round(row * ch)) + pad_crop,
        int(round((col + 1) * cw)) - pad_crop,
        int(round((row + 1) * ch)) - pad_crop,
    )).convert("RGBA")
    w, h = cell.size
    px = cell.load()
    if mode == "global":
        for y in range(h):
            for x in range(w):
                r, g, b, _ = px[x, y]
                m = min(r, b) - g
                if m >= 150:
                    px[x, y] = (0, 0, 0, 0)
                elif m > 4:
                    bg_frac = (m - 4) / 146.0
                    a = max(0.0, min(1.0, 1.0 - bg_frac))
                    if a <= 0.04:
                        px[x, y] = (0, 0, 0, 0)
                    else:
                        rf = max(0, min(255, int(round((r - (1.0 - a) * 255.0) / a))))
                        gf = max(0, min(255, int(round(g / a))))
                        bf = max(0, min(255, int(round((b - (1.0 - a) * 255.0) / a))))
                        if min(rf, bf) > gf:
                            if rf >= bf:
                                bf = gf
                            else:
                                rf = gf
                        px[x, y] = (rf, gf, bf, int(round(a * 255)))
    else:
        bg = [[False] * w for _ in range(h)]
        q = deque()
        green = (mode == "flood_green")

        def score(r, g, b):
            return (g - max(r, b)) if green else (min(r, b) - g)

        def is_hole(r, g, b, m):
            if green:
                return g >= 190 and r <= 85 and b <= 85 and m >= 120
            return r >= 190 and b >= 190 and g <= 85 and m >= 120

        for y in range(h):
            for x in range(w):
                r, g, b, _ = px[x, y]
                m = score(r, g, b)
                on_border = (x == 0 or x == w - 1 or y == 0 or y == h - 1)
                if (on_border and m >= 55) or is_hole(r, g, b, m):
                    bg[y][x] = True
                    q.append((x, y))
        while q:
            cx, cy = q.popleft()
            for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                if 0 <= nx < w and 0 <= ny < h and not bg[ny][nx]:
                    r, g, b, _ = px[nx, ny]
                    if score(r, g, b) >= 55:
                        bg[ny][nx] = True
                        q.append((nx, ny))
        near_bg = [[False] * w for _ in range(h)]
        frontier = [(x, y) for y in range(h) for x in range(w) if bg[y][x]]
        for _ in range(3):
            nxt = []
            for cx, cy in frontier:
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        if dx == 0 and dy == 0:
                            continue
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h and not bg[ny][nx] and not near_bg[ny][nx]:
                            near_bg[ny][nx] = True
                            nxt.append((nx, ny))
            frontier = nxt
        for y in range(h):
            for x in range(w):
                if bg[y][x]:
                    px[x, y] = (0, 0, 0, 0)
                elif near_bg[y][x]:
                    r, g, b, _ = px[x, y]
                    m = score(r, g, b)
                    if m > 6:
                        a = max(0.0, min(1.0, 1.0 - (m - 6) / 140.0))
                        if a <= 0.04:
                            px[x, y] = (0, 0, 0, 0)
                        elif green:
                            rf = max(0, min(255, int(round(r / a))))
                            gf = max(0, min(255, int(round((g - (1.0 - a) * 255.0) / a))))
                            bf = max(0, min(255, int(round(b / a))))
                            gf = min(gf, max(rf, bf))
                            px[x, y] = (rf, gf, bf, int(round(a * 255)))
                        else:
                            rf = max(0, min(255, int(round((r - (1.0 - a) * 255.0) / a))))
                            gf = max(0, min(255, int(round(g / a))))
                            bf = max(0, min(255, int(round((b - (1.0 - a) * 255.0) / a))))
                            if min(rf, bf) > gf:
                                if rf >= bf:
                                    bf = gf
                                else:
                                    rf = gf
                            px[x, y] = (rf, gf, bf, int(round(a * 255)))
    # Trim to foreground pixels (alpha > 24) and fit centered into BIG x BIG with ~3% margin.
    alpha_band = cell.getchannel("A").point(lambda v: 255 if v > 24 else 0)
    bbox = alpha_band.getbbox()
    if not bbox:
        return cell.resize((BIG, BIG), Image.Resampling.LANCZOS)
    cropped = cell.crop(bbox)
    bw, bh = cropped.size
    margin = int(round(BIG * 0.03))
    target = BIG - 2 * margin
    scale = min(target / bw, target / bh)
    nw, nh = max(1, int(round(bw * scale))), max(1, int(round(bh * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (BIG, BIG), CLEAR)
    out.alpha_composite(resized, ((BIG - nw) // 2, (BIG - nh) // 2))
    return out


def draw(key):
    if key in SHEET_MAP:
        fname, cols, rows, idx, mode = SHEET_MAP[key]
        sheet = load_sheet(fname)
        if sheet is not None:
            return extract_from_sheet(sheet, idx, cols, rows, mode)
    hand = draw_hand(key)
    if hand:
        return hand
    if key == "heart":
        im = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        heart(d, 16, 14, 16, RIM)
        heart(d, 16, 14, 13.4, RED)
        return im
    if key == "angry":
        im, d = face((255, 110, 60), (205, 28, 18))
    elif key == "devil":
        im, d = face((190, 100, 255), (118, 30, 190))
    else:
        im, d = face()
    if key == "smile":
        eyes(d); smile(d)
    elif key == "grin":
        eyes(d, 6, 13); open_mouth(d)
    elif key == "laugh":
        line(d, (8, 7.5, 13, 10.5, 8, 13.5), 2.6)
        line(d, (24, 7.5, 19, 10.5, 24, 13.5), 2.6)
        open_mouth(d, (5, 11, 27, 29))
    elif key == "sad":
        eyes(d, 9, 16); sad(d)
    elif key == "wink":
        eyes(d, left=False)
        arc(d, (7, 8.5, 14.5, 16), 200, 340, 3)
        smile(d)
    elif key == "tongue":
        eyes(d)
        line(d, (9, 20.5, 23, 20.5), 2.6)
        d.chord(U(12.5, 14, 20.5, 28.5), 0, 180, fill=RED)
    elif key == "surprised":
        eyes(d, 6, 13); d.ellipse(U(12.5, 17.5, 19.5, 27.5), fill=INK)
    elif key == "neutral":
        eyes(d); line(d, (9.5, 22, 22.5, 22), 3)
    elif key == "confused":
        eyes(d); line(d, (9.5, 24, 22.5, 19.5), 3)
    elif key == "cry":
        eyes(d, 7, 14); sad(d)
        for x in (11, 21):
            d.polygon([U(x, 14), U(x - 2.4, 19), U(x + 2.4, 19)], fill=BLUE)
            d.ellipse(U(x - 2.4, 16.8, x + 2.4, 21.6), fill=BLUE)
    elif key == "kiss":
        arc(d, (8, 8, 14, 14), 200, 340, 2.6)
        arc(d, (18, 8, 24, 14), 200, 340, 2.6)
        d.ellipse(U(11.5, 17.5, 18.5, 26.5), fill=(214, 24, 60, 255))
        d.line(U(12.5, 22, 17.5, 22), fill=(120, 0, 30, 255), width=int(1.2 * K))
        heart(d, 25.5, 21.5, 5, RED)
    elif key == "cool":
        d.rounded_rectangle(U(3.5, 8.5, 14.5, 15.5), int(2.5 * K), fill=INK)
        d.rounded_rectangle(U(17.5, 8.5, 28.5, 15.5), int(2.5 * K), fill=INK)
        line(d, (13, 10.5, 19, 10.5), 2)
        smile(d, (7, 9, 25, 26))
    elif key == "angry":
        line(d, (7, 6.5, 13.5, 9.5), 2.6)
        line(d, (25, 6.5, 18.5, 9.5), 2.6)
        eyes(d, 10, 16); sad(d)
    elif key == "devil":
        d.polygon([U(3, 8), U(2, 0), U(9, 3.5)], fill=RED)
        d.polygon([U(29, 8), U(30, 0), U(23, 3.5)], fill=RED)
        line(d, (7, 7, 13.5, 10), 2.6)
        line(d, (25, 7, 18.5, 10), 2.6)
        eyes(d, 10.5, 16)
        smile(d, (6, 8, 26, 26))
    elif key == "happy":
        line(d, (8, 13, 11, 9, 14, 13), 2.6)
        line(d, (18, 13, 21, 9, 24, 13), 2.6)
        open_mouth(d, (8, 13, 24, 27), teeth=False, tongue=True)
    elif key == "shocked":
        d.ellipse(U(7.5, 9.5, 12.5, 15.5), fill=INK)
        d.ellipse(U(16, 4.5, 28, 16.5), fill=WHITE, outline=INK, width=int(2.2 * K))
        d.ellipse(U(19.5, 8, 24.5, 13), fill=INK)
        d.ellipse(U(12, 19, 19, 27), fill=INK)
    return im


KEYS = ["smile", "grin", "laugh", "sad", "wink", "tongue", "surprised", "neutral", "confused", "cry", "kiss",
        "heart", "cool", "angry", "devil", "happy", "shocked",
        "joy", "rofl", "unamused", "yum", "hug", "hearteyes", "hearts", "sick", "nauseated", "vomit",
        "sneeze", "spiral", "dizzy", "zany", "angel", "clown", "poop", "skull", "skullbones", "ghost",
        "like", "dislike", "ok", "victory", "wave", "clap", "pray", "muscle", "salute", "facepalm", "handshake",
        "point", "callme", "horns", "write", "fingerheart", "crossed"]


def write_tga(rgba, path):
    w, h = rgba.size
    header = bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w & 255, w >> 8, h & 255, h >> 8, 32, 8])
    px = rgba.load()
    body = bytearray()
    for y in range(h - 1, -1, -1):      # bottom-left origin
        for x in range(w):
            r, g, b, a = px[x, y]
            body += bytes((b, g, r, a))
    with open(path, "wb") as f:
        f.write(header + body)


if __name__ == "__main__":
    out_dir = sys.argv[1]
    write_tga(Image.new("RGBA", (4, 4), CLEAR), os.path.join(out_dir, "Blank.tga"))
    sizes = (14, 18, 23, 40)
    sheet = Image.new("RGBA", (len(KEYS) * 44 + 8, sum(s + 8 for s in sizes) + 8), (28, 26, 24, 255))
    for i, key in enumerate(KEYS):
        art = draw(key)
        filt = Image.Resampling.LANCZOS if key in SHEET_MAP else Image.BOX
        big, small = art.resize((64, 64), filt), art.resize((32, 32), filt)
        write_tga(big, os.path.join(out_dir, "Smiley-%s.tga" % key))
        write_tga(small, os.path.join(out_dir, "Smiley-%s-32.tga" % key))
        y = 6
        for s in sizes:                     # preview as the client draws it: the file closest above, bilinear
            src = small if s <= 32 else big
            sheet.alpha_composite(src.resize((s, s), Image.BILINEAR), (6 + i * 44, y))
            y += s + 8
    if len(sys.argv) > 2:
        sheet.save(sys.argv[2])
    print("%d smileys (64 and 32 px) written to %s" % (len(KEYS), out_dir))
