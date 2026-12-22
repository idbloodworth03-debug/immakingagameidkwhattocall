"""Draws the fights' impact pictures into game/art/fx/: chunky, opaque toy
cells with a thick dark ink outline, to sit over the animals for a moment
where a blow lands (scripts/fx/fx_layer.gd "impact"; which one for which
attack style, how big and how long: data/feel.json "impacts").

    impact_pow      an irregular 9-point starburst: ink, orange, yellow, cream
    impact_claw     three parallel diagonal slashes, tapered and curved
    impact_bite     two jaws of four big teeth snapping shut
    impact_puff     a dust cloud: five round blobs, shaded underneath
    impact_splat    a splat of green goo with drops
    impact_twinkle  a 4-point star

And the flames' noise (scripts/fx/flame.gdshader): noise_flame.png, a
128-pixel picture of soft cloudy noise that repeats without a seam, a
different cloud in its red, green and blue. The shader scrolls it up a
flame to make it lick and flicker.

Each is drawn at 4x with PIL and shrunk (premultiplied, Lanczos), so the
edges come out smooth; the outline is thick enough to read on a 40-pixel
cell. Godot imports them lossless with mipmaps (project.godot's texture
defaults: no rule needed).

    python3 tools/make_fx_art.py            (writes the pictures)
    python3 tools/make_fx_art.py --preview out.png   (and a contact sheet at 40, 64 and 96 px)
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "game", "art", "fx")
SIZE = 256           # pixels of each picture
SS = 4               # drawn this many times bigger, then shrunk
BIG = SIZE * SS
INK_W = 13 * SS      # the ink outline's width (13 of 256: 2 pixels on a 40-pixel cell)

INK = "#3a2314"
ORANGE = "#ff8a2a"
YELLOW = "#ffd64a"
CREAM = "#fff7de"
CREAM_SHADE = "#f2dcae"
DUST = "#e8d2a6"
DUST_SHADE = "#c9a877"
DUST_LIGHT = "#f8ead0"
GOO = "#8be05a"
GOO_SHADE = "#5fb83a"
GOO_LIGHT = "#d4f7b0"


# --- Drawing helpers ----------------------------------------------------------

def canvas():
    img = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def inked_polygon(d, pts, width=INK_W):
    """The ink under a polygon: the polygon grown by `width` all round
    (round corners), so the fill drawn after it leaves an even outline."""
    d.polygon(pts, fill=INK)
    closed = list(pts) + [pts[0]]
    d.line(closed, fill=INK, width=int(width * 2), joint="curve")
    r = width
    for x, y in pts:
        d.ellipse([x - r, y - r, x + r, y + r], fill=INK)


def circle(d, cx, cy, r, fill):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=fill)


def star(cx, cy, points, outer, inner, turn=0.0, jitter=None):
    """A star polygon: `points` spikes, `outer` and `inner` radii (each
    spike's own from `jitter`: [(outer share, inner share, angle nudge)])."""
    pts = []
    for i in range(points * 2):
        k = i // 2
        ro, ri, nudge = jitter[k] if jitter else (1.0, 1.0, 0.0)
        ang = turn + math.pi * i / points + (nudge if i % 2 == 0 else nudge * 0.5)
        r = outer * ro if i % 2 == 0 else inner * ri
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return pts


def scale_about(pts, cx, cy, k):
    return [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in pts]


def shrink(img):
    """4x down to the picture's size, premultiplied so the edges stay clean."""
    return img.convert("RGBa").resize((SIZE, SIZE), Image.LANCZOS).convert("RGBA")


def tapered_stroke(path, width, taper_in=0.35, taper_out=0.35):
    """A polygon round a curve (a list of points): `width` across at its
    thickest, tapering to sharp points at both ends."""
    n = len(path)
    left, right = [], []
    for i, (x, y) in enumerate(path):
        u = i / (n - 1)
        if u < taper_in:
            w = (u / taper_in) ** 0.7
        elif u > 1 - taper_out:
            w = ((1 - u) / taper_out) ** 0.7
        else:
            w = 1.0
        w *= width / 2
        x0, y0 = path[max(0, i - 1)]
        x1, y1 = path[min(n - 1, i + 1)]
        tx, ty = x1 - x0, y1 - y0
        length = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / length, tx / length
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left + right[::-1]


def bezier(p0, p1, p2, steps=40):
    out = []
    for i in range(steps + 1):
        t = i / steps
        a = (1 - t) ** 2
        b = 2 * (1 - t) * t
        c = t * t
        out.append((a * p0[0] + b * p1[0] + c * p2[0], a * p0[1] + b * p1[1] + c * p2[1]))
    return out


# --- The pictures ---------------------------------------------------------------

def pow_burst():
    img, d = canvas()
    c = BIG / 2
    rng = random.Random(9)
    jitter = [(rng.uniform(0.86, 1.0), rng.uniform(0.9, 1.08), rng.uniform(-0.12, 0.12)) for _ in range(9)]
    outer = star(c, c, 9, BIG * 0.44, BIG * 0.27, -math.pi / 2, jitter)
    inked_polygon(d, outer)
    d.polygon(outer, fill=ORANGE)
    # A yellow star inside, turned a little, and a cream core.
    mid = star(c, c + BIG * 0.01, 9, BIG * 0.32, BIG * 0.2, -math.pi / 2 + 0.06, jitter)
    d.polygon(mid, fill=YELLOW)
    core = star(c, c + BIG * 0.015, 9, BIG * 0.19, BIG * 0.13, -math.pi / 2 + 0.12, jitter)
    d.polygon(core, fill=CREAM)
    # A shine on the cream, up and to the left (the light's side).
    circle(d, c - BIG * 0.05, c - BIG * 0.05, BIG * 0.035, "#ffffff")
    return img


def claw():
    img, d = canvas()
    strokes = []
    for i in range(3):
        # Top right to bottom left, bowing out a little; the middle one
        # longest; side by side across the slash.
        off = (i - 1) * BIG * 0.235
        reach = 1.0 if i == 1 else 0.84
        across = (off * 0.7071, off * 0.7071)
        p0 = (BIG * 0.74 + across[0], BIG * 0.2 + across[1])
        p2 = (BIG * 0.24 + across[0], BIG * 0.78 + across[1])
        mx, my = (p0[0] + p2[0]) / 2, (p0[1] + p2[1]) / 2
        p0 = (mx + (p0[0] - mx) * reach, my + (p0[1] - my) * reach)
        p2 = (mx + (p2[0] - mx) * reach, my + (p2[1] - my) * reach)
        p1 = (mx + BIG * 0.08, my + BIG * 0.08)
        strokes.append((bezier(p0, p1, p2, 48), BIG * (0.13 if i == 1 else 0.115)))
    for path, width in strokes:
        inked_polygon(d, tapered_stroke(path, width, 0.4, 0.3))
    # Each slash shaded along its lower edge: the shade, then the cream a
    # little narrower and up to the left.
    for path, width in strokes:
        d.polygon(tapered_stroke(path, width, 0.4, 0.3), fill=CREAM_SHADE)
        d.polygon(tapered_stroke([(x - BIG * 0.012, y - BIG * 0.012) for x, y in path], width * 0.72, 0.4, 0.3), fill=CREAM)
    return img


def bite():
    img, d = canvas()
    c = BIG / 2
    teeth = 4
    gap = BIG * 0.135      # from the middle line to each jaw's gum line
    bow = BIG * 0.06       # how much each jaw curves (an upper "n", a lower "u")
    band = BIG * 0.085     # the jaw's own thickness
    long = BIG * 0.165     # a tooth's length: the tips just pass each other
    span = BIG * 0.74
    w = span / teeth
    gums, fangs = [], []
    # The upper jaw sits half a tooth to the left, the lower half a tooth to
    # the right, so the teeth close between each other.
    for jaw, x_left in ((-1, BIG * 0.5 - span / 2 - w * 0.25), (1, BIG * 0.5 - span / 2 + w * 0.25)):
        def line(x):
            u = (x - (x_left + span / 2)) / (span / 2)
            return c + jaw * (gap + bow * (1 - u * u))
        xs = [x_left + span * k / 24 for k in range(25)]
        edge = [(x, line(x)) for x in xs]
        back = [(x, line(x) + jaw * band) for x in reversed(xs)]
        gums.append(edge + back)
        for t in range(teeth):
            x0 = x_left + w * t + w * 0.04
            x1 = x0 + w * 0.92
            xm = (x0 + x1) / 2
            tip = (xm, line(xm) - jaw * long)
            left = bezier((x0, line(x0)), (x0 + w * 0.08, line(x0) - jaw * long * 0.75), tip, 12)
            right = bezier(tip, (x1 - w * 0.08, line(x1) - jaw * long * 0.75), (x1, line(x1)), 12)
            fangs.append((left + right[1:], tip, (x1, line(x1)), xm, jaw))
    for g in gums:
        inked_polygon(d, g)
    for f in fangs:
        inked_polygon(d, f[0])
    for g in gums:
        d.polygon(g, fill=CREAM_SHADE)
    for f in fangs:
        d.polygon(f[0], fill=CREAM)
    # Each tooth shaded down its right side.
    for pts, tip, foot, xm, jaw in fangs:
        half = [p for p in pts if p[0] >= xm - 1]
        d.polygon([tip] + [(xm + (x - xm) * 0.5, y) for x, y in half] + half[::-1], fill=CREAM_SHADE)
    return img


def puff():
    img, d = canvas()
    c = BIG / 2
    blobs = [(-0.2, 0.06, 0.2), (0.0, -0.08, 0.25), (0.21, 0.04, 0.2), (-0.08, 0.17, 0.17), (0.12, 0.17, 0.16)]
    blobs = [(c + x * BIG, c + y * BIG, r * BIG) for x, y, r in blobs]
    for x, y, r in blobs:
        circle(d, x, y, r + INK_W, INK)
    # Each blob shaded underneath: its shade color, then its own color a
    # little smaller and up to the left, then a light dab.
    for x, y, r in blobs:
        circle(d, x, y, r, DUST_SHADE)
    for x, y, r in blobs:
        circle(d, x - r * 0.07, y - r * 0.1, r * 0.86, DUST)
    for x, y, r in blobs[:3]:
        circle(d, x - r * 0.36, y - r * 0.38, r * 0.16, DUST_LIGHT)
    return img


def splat():
    img, d = canvas()
    c = BIG / 2
    rng = random.Random(4)
    # A round middle with stubby arms of goo ending in blobs, and a few
    # drops flung off it.
    arms = []
    for i in range(7):
        a = 2 * math.pi * (i + rng.uniform(-0.25, 0.25)) / 7 - 0.4
        far = BIG * rng.uniform(0.2, 0.3)
        arms.append((c + math.cos(a) * far, c + math.sin(a) * far * 0.9, BIG * rng.uniform(0.045, 0.065), a))
    drops = []
    for i in range(4):
        a = 2 * math.pi * (i + 0.5 + rng.uniform(-0.15, 0.15)) / 4 - 0.4
        far = BIG * rng.uniform(0.37, 0.41)
        drops.append((c + math.cos(a) * far, c + math.sin(a) * far * 0.9, BIG * rng.uniform(0.045, 0.06)))
    middle = BIG * 0.2

    def body(draw, grow, color, dx=0.0, dy=0.0, k=1.0):
        circle(draw, c + dx, c + dy, middle * k + grow, color)
        for x, y, r, a in arms:
            x2, y2 = c + (x - c) * k + dx, c + (y - c) * k + dy
            draw.line([(c + dx, c + dy), (x2, y2)], fill=color, width=int(2 * (r * 1.1 * k + grow)))
            circle(draw, x2, y2, r * 1.25 * k + grow, color)

    body(d, INK_W, INK)
    for x, y, r in drops:
        circle(d, x, y, r + INK_W, INK)
    body(d, 0, GOO_SHADE)
    body(d, 0, GOO, -BIG * 0.012, -BIG * 0.016, 0.88)
    for x, y, r in drops:
        circle(d, x, y, r, GOO_SHADE)
        circle(d, x - r * 0.12, y - r * 0.15, r * 0.8, GOO)
        circle(d, x - r * 0.32, y - r * 0.32, r * 0.26, GOO_LIGHT)
    circle(d, c - BIG * 0.07, c - BIG * 0.07, BIG * 0.05, GOO_LIGHT)
    circle(d, c + BIG * 0.0, c - BIG * 0.12, BIG * 0.022, GOO_LIGHT)
    return img


def twinkle():
    img, d = canvas()
    c = BIG / 2
    pts = []
    for i in range(8):
        a = -math.pi / 2 + math.pi * i / 4
        r = BIG * (0.42 if i % 2 == 0 else 0.11)
        pts.append((c + math.cos(a) * r, c + math.sin(a) * r))
    # Curved sides: each spike's edges bow inward (a sparkle, not a cross).
    curved = []
    for i in range(8):
        p, q = pts[i], pts[(i + 1) % 8]
        for k in range(10):
            t = k / 10
            x = p[0] + (q[0] - p[0]) * t
            y = p[1] + (q[1] - p[1]) * t
            pull = math.sin(math.pi * t) * 0.16
            curved.append((x + (c - x) * pull, y + (c - y) * pull))
    inked_polygon(d, curved)
    d.polygon(curved, fill=YELLOW)
    d.polygon(scale_about(curved, c, c, 0.45), fill=CREAM)
    circle(d, c - BIG * 0.03, c - BIG * 0.04, BIG * 0.025, "#ffffff")
    return img


def flame_noise(size=128):
    """Cloudy noise that repeats without a seam: three sizes of soft blobs
    added up (4, 8 and 16 across the picture), a different cloud in each
    of red, green and blue."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    layers = []
    for channel in range(3):
        rng = random.Random(71 + channel * 13)
        grids = []
        for cells in (4, 8, 16):
            grids.append((cells, [[rng.random() for _ in range(cells)] for _ in range(cells)]))
        layers.append(grids)

    def smooth(t):
        return t * t * (3.0 - 2.0 * t)

    def sample(grids, x, y):
        total, weight, amp = 0.0, 0.0, 1.0
        for cells, grid in grids:
            fx, fy = x * cells, y * cells
            x0, y0 = int(fx) % cells, int(fy) % cells
            x1, y1 = (x0 + 1) % cells, (y0 + 1) % cells
            tx, ty = smooth(fx - int(fx)), smooth(fy - int(fy))
            top = grid[y0][x0] + (grid[y0][x1] - grid[y0][x0]) * tx
            low = grid[y1][x0] + (grid[y1][x1] - grid[y1][x0]) * tx
            total += (top + (low - top) * ty) * amp
            weight += amp
            amp *= 0.5
        return total / weight

    values = [[[sample(layers[c], x / size, y / size) for c in range(3)] for x in range(size)] for y in range(size)]
    # Stretched to use the whole range, so the shader's thresholds mean the same every time.
    for c in range(3):
        low = min(values[y][x][c] for y in range(size) for x in range(size))
        high = max(values[y][x][c] for y in range(size) for x in range(size))
        for y in range(size):
            for x in range(size):
                values[y][x][c] = (values[y][x][c] - low) / (high - low)
    for y in range(size):
        for x in range(size):
            px[x, y] = tuple(int(round(v * 255)) for v in values[y][x])
    return img


PICTURES = {
    "impact_pow": pow_burst,
    "impact_claw": claw,
    "impact_bite": bite,
    "impact_puff": puff,
    "impact_splat": splat,
    "impact_twinkle": twinkle,
}


def preview(path, images):
    """A contact sheet: each picture at 40, 64 and 96 pixels on grass."""
    sizes = [40, 64, 96]
    w = sum(sizes) + 20 * (len(sizes) + 1)
    h = (max(sizes) + 20) * len(images) + 20
    sheet = Image.new("RGBA", (w, h), (95, 158, 79, 255))
    y = 20
    for img in images.values():
        x = 20
        for s in sizes:
            small = img.resize((s, s), Image.LANCZOS)
            sheet.alpha_composite(small, (x, y + (max(sizes) - s) // 2))
            x += s + 20
        y += max(sizes) + 20
    sheet.save(path)


def main():
    os.makedirs(OUT, exist_ok=True)
    made = {}
    for name, draw in PICTURES.items():
        img = shrink(draw())
        img.save(os.path.join(OUT, name + ".png"), optimize=True)
        made[name] = img
    flame_noise().save(os.path.join(OUT, "noise_flame.png"), optimize=True)
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1], made)
    print("%d impact pictures and the flames' noise written to %s" % (len(made), OUT))


if __name__ == "__main__":
    main()
