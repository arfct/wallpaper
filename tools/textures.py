# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "scipy", "pillow"]
# ///
"""Draws the wallpaper's textures and writes them where Android and the Mac read them.

    uv run tools/textures.py [--sheet sheet.png]

Each texture is one tile, first drawn as a height, then kept as the normals of
that surface. A kept tile is raw DEFLATE of: width and height as big-endian
16-bit numbers, then three planes of width x height bytes:

    x      the normal's slope across, 128 flat, more leaning right
    y      the normal's slope down, 128 flat, more leaning down
    sheen  how much the thread or surface itself catches the light, 128 none

All drawing wraps at the tile's edges.
"""
import argparse
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
OUT = [
    ROOT / "android/wallpaper-core/src/main/resources/com/artifact/wallpaper/core/textures",
    ROOT / "apple/WallpaperKit/Sources/WallpaperKit/Textures",
]


def blur(a, s):
    return ndimage.gaussian_filter(a, s, mode="wrap")


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def pack(height, sheen, slope, step=4):
    """The tile's planes. `slope` is the height's steepest useful fall per pixel, kept as a whole lean; `step` rounds
    a rough surface's bytes, which no one can see under the wallpaper's noise and which halves the file."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2
    nx, ny = -dx / slope, -dy / slope
    long = np.maximum(np.hypot(nx, ny), 1e-9)
    # Steeper than the scale bends over, not clipped, so an edge keeps its direction.
    k = np.tanh(long) / long
    return np.stack([np.clip(128 + step * np.rint(127 * v / step), 1, 255) for v in (nx * k, ny * k, np.clip(sheen, -1, 1))]).astype(np.uint8)


# --- damask -----------------------------------------------------------------


class Ink:
    """A mask drawn 3 times over size in units of the tile's width, mirrored left to right and half-dropped."""

    SS = 3

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.image = Image.new("L", (w * self.SS, h * self.SS), 0)
        self.draw = ImageDraw.Draw(self.image)

    def shape(self, points, fill=255):
        """`points` with x from the motif's middle and y up from its center, tile widths."""
        s = self.w * self.SS
        rise = self.h / self.w
        for mirror in (1, -1):
            for cx, cy in ((0.5, rise / 2), (0.0, 0.0)):
                for ox in (-1, 0, 1):
                    for oy in (-rise, 0, rise):
                        p = [((cx + ox + mirror * x) * s, (cy + oy - y) * s) for x, y in points]
                        self.draw.polygon(p, fill=fill)

    def mask(self):
        a = np.asarray(self.image, float) / 255
        k = self.SS
        return a.reshape(self.h, k, self.w, k).mean((1, 3))


def bezier(p, n=40):
    t = np.linspace(0, 1, n)[:, None]
    a, b, c, d = (np.array(q, float) for q in p)
    return (1 - t) ** 3 * a + 3 * t * (1 - t) ** 2 * b + 3 * t * t * (1 - t) * c + t**3 * d


def ribbon(spine, width):
    """The outline of `spine` with `width(t)` to each side."""
    d = np.gradient(spine, axis=0)
    n = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(*d.T), 1e-9)[:, None]
    w = np.array([width(t) for t in np.linspace(0, 1, len(spine))])[:, None]
    return [tuple(q) for q in np.concatenate([spine + n * w, (spine - n * w)[::-1]])]


def leaf(ink, at, angle, length, width, curl=0.0, vein=True, gap=0.0):
    """A pointed leaf from `at` toward `angle` (degrees, 90 up), its tip turned by `curl`, with `gap` cleared around it."""
    a, b = np.radians(angle), np.radians(angle + curl)
    p0 = np.array(at, float)
    p1 = p0 + length * 0.4 * np.array([np.cos(a), np.sin(a)])
    p3 = p1 + length * 0.6 * np.array([np.cos(b), np.sin(b)])
    p2 = p1 + (p3 - p1) * 0.45
    spine = bezier((p0, p1, p2, p3))
    if gap:
        ink.shape(ribbon(spine, lambda t: gap + (width * np.sin(np.pi * t**0.72) ** 0.85 if 0 < t < 1 else 0)), 0)
    ink.shape(ribbon(spine, lambda t: width * np.sin(np.pi * t**0.72) ** 0.85 if 0 < t < 1 else 0))
    if vein:
        ink.shape(ribbon(spine[4:-9], lambda t: 0.0042 * (1 - t) + 0.001), 0)


def frond(ink, curve, leaves, size, side, stem=0.008, spread=52, taper=0.55):
    """A stem along `curve` with `leaves` leaflets along its `side` (1 left of the way it runs, -1 right, 0 both)."""
    spine = bezier(curve, 80)
    d = np.gradient(spine, axis=0)
    for i in range(leaves):
        t = (i + 0.6) / leaves
        k = int(t * 79)
        way = np.degrees(np.arctan2(d[k, 1], d[k, 0]))
        long = size * (1 - taper * abs(2 * t - 0.8) ** 1.5)
        for s in (1, -1) if side == 0 else (side,):
            leaf(ink, spine[k], way + s * spread, long, long * 0.27, -s * 38)
    ink.shape(ribbon(spine, lambda t: stem * (1.25 - 0.8 * t)))
    end = np.degrees(np.arctan2(d[-1, 1], d[-1, 0]))
    leaf(ink, spine[-1], end, size * 0.8, size * 0.2)


def disc(ink, x, y, r, fill=255):
    ink.shape([(x + r * np.cos(a), y + r * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 40)], fill)


def damask():
    w, h = 640, 960
    ink = Ink(w, h)
    # The ogee: two garlands that part around each motif and meet between them.
    rise = 1.5
    ys = np.linspace(-rise / 2, rise / 2, 200)
    ogee = lambda y: 0.25 + 0.205 * np.cos(2 * np.pi * y / rise)
    line = np.stack([ogee(ys), ys], 1)
    ink.shape(ribbon(line, lambda t: 0.0085))
    for y in np.linspace(-rise / 2, rise / 2, 15)[:-1] + 0.03:
        way = np.degrees(np.arctan2(1, -0.205 * 2 * np.pi / rise * np.sin(2 * np.pi * y / rise)))
        leaf(ink, (ogee(y), y), way + 40, 0.082, 0.019, -30)
        leaf(ink, (ogee(y), y + 0.035), way - 40, 0.082, 0.019, 30)
    # The palmette: broad leaves that turn out at the tips, narrow ones between, and a bud of nested petals.
    for angle, long, wide, curl in ((81, 0.33, 0.017, -6), (59, 0.30, 0.017, -20), (37, 0.265, 0.016, -34)):
        leaf(ink, (0.02, 0.03), angle, long, wide, curl, vein=False)
    leaf(ink, (0, 0.04), 90, 0.43, 0.050, gap=0.007)
    for angle, long, wide, curl in ((69, 0.36, 0.046, -38), (47, 0.33, 0.046, -52), (24, 0.29, 0.042, -66), (2, 0.22, 0.034, -78)):
        leaf(ink, (0.024, 0.02), angle, long, wide, curl, gap=0.007)
    for wide, foot, top, fill in ((0.098, -0.092, 0.222, 0), (0.090, -0.085, 0.212, 255), (0.066, -0.066, 0.165, 0), (0.058, -0.060, 0.155, 255), (0.035, -0.042, 0.100, 0), (0.027, -0.036, 0.088, 255)):
        side = [(wide * np.sin(np.pi * t**0.72) ** 0.9 if 0 < t < 1 else 0, foot + (top - foot) * t) for t in np.linspace(0, 1, 40)]
        ink.shape(side, fill)
    # The acanthus scrolls under it, and the small ones over it.
    frond(ink, ((0.0, -0.36), (0.12, -0.42), (0.30, -0.28), (0.245, -0.09)), 8, 0.125, -1, stem=0.013)
    leaf(ink, (0.004, -0.335), 18, 0.215, 0.030, 78)
    leaf(ink, (0.004, -0.275), 38, 0.150, 0.026, 74)
    leaf(ink, (0.004, -0.205), 52, 0.085, 0.017, 60)
    disc(ink, 0.178, -0.105, 0.012)
    # The stem's foot: a trefoil and a drop.
    ink.shape(ribbon(np.array([(0.0, y) for y in np.linspace(-0.52, -0.06, 20)]), lambda t: 0.010))
    leaf(ink, (0, -0.40), -90, 0.19, 0.034)
    leaf(ink, (0.006, -0.40), -52, 0.15, 0.027, 45)
    leaf(ink, (0.006, -0.37), -20, 0.12, 0.022, 50)
    disc(ink, 0, -0.61, 0.013)
    # The crown.
    disc(ink, 0, 0.485, 0.014)
    leaf(ink, (0.006, 0.50), 42, 0.085, 0.017, 45)
    leaf(ink, (0, 0.505), 90, 0.11, 0.021)
    mask = blur(ink.mask(), 0.8)
    inside = ndimage.distance_transform_edt(np.tile(mask, (3, 3)) > 0.5)[h : 2 * h, w : 2 * w]
    # Raised like brocade: a round shoulder to a level top.
    height = blur(9.0 * (1 - np.exp(-inside / 5.0)), 1.3)
    # Satin over a ribbed ground, whose cords run across.
    y, _ = np.mgrid[0:h, 0:w]
    cords = np.cos(2 * np.pi * y / 6)
    height += (1 - mask) * cords * 0.28
    return pack(height, 0.62 * mask - 0.16, 1.0)


# --- cloth and wall ---------------------------------------------------------


def noise(rng, h, w, sy, sx):
    a = ndimage.gaussian_filter(rng.standard_normal((h, w)), (sy, sx), mode="wrap")
    return a / a.std()


def linen():
    n, pitch = 384, 8
    rng = np.random.default_rng(3)
    y, x = np.mgrid[0:n, 0:n].astype(float)
    # Each thread wanders and swells along its length.
    wx = x + 0.75 * noise(rng, n, n, 26, 2.5)
    wy = y + 0.75 * noise(rng, n, n, 2.5, 26)
    swell_x = np.repeat(noise(rng, n, n // pitch, 40, 0.01), pitch, 1)
    swell_y = np.repeat(noise(rng, n // pitch, n, 0.01, 40), pitch, 0)
    warp = np.abs(np.cos(np.pi * wx / pitch)) ** 0.7
    weft = np.abs(np.cos(np.pi * wy / pitch)) ** 0.7
    over = np.where((np.floor(wx / pitch + 0.5) + np.floor(wy / pitch + 0.5)) % 2 == 0, 1.0, -1.0)
    over = blur(over, 1.0)
    height = np.maximum(warp * (1.6 + 0.7 * over + 0.28 * swell_x), weft * (1.6 - 0.7 * over + 0.28 * swell_y))
    slub = 0.16 * blur(swell_x, 1.0) + 0.16 * blur(swell_y, 1.0)
    return pack(blur(height, 0.8), slub + 0.10 * over, 0.62)


def herringbone():
    # Twill that turns every column: diagonal cords, mirrored.
    w, h, col, pitch = 256, 256, 64, 16
    y, x = np.mgrid[0:h, 0:w].astype(float)
    u = x % (2 * col)
    way = np.where(u < col, u, 2 * col - u)
    turn = np.where(u < col, 1.0, -1.0)
    # The columns are set half a cord apart, so the points of the chevrons break.
    phase = way + y + np.where(u < col, 0, pitch / 2)
    cord = np.abs(np.cos(np.pi * phase / pitch)) ** 0.75
    ply = 0.13 * np.cos(2 * np.pi * (way - y) / 8)
    rng = np.random.default_rng(5)
    height = 4.2 * cord + ply * 2 + 0.25 * noise(rng, h, w, 1.2, 1.2)
    return pack(blur(height, 0.9), 0.15 * blur(turn, 1.2), 0.75)


def fluted():
    # Reeded plaster: round ribs with a narrow groove between.
    w, h, pitch = 192, 64, 48
    _, x = np.mgrid[0:h, 0:w].astype(float)
    u = (x % pitch) / pitch * 2 - 1 + 1 / pitch
    height = 15 * np.sqrt(np.clip(1 - (0.96 * u) ** 2, 0, 1))
    return pack(blur(height, 0.8), np.zeros((h, w)), 1.05, step=1)


def plaster():
    # Trowelled: broad overlapping strokes, each a plane with a lip, over fine grit.
    n = 576
    rng = np.random.default_rng(11)
    y, x = np.mgrid[0:n, 0:n].astype(float)
    height = 0.8 * noise(rng, n, n, 40, 40)
    warp = [7 * noise(rng, n, n, 22, 22) for _ in "xy"]
    for _ in range(170):
        cx, cy, a = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0, np.pi)
        long, wide = rng.uniform(60, 150), rng.uniform(22, 54)
        dx = (x - cx + n / 2) % n - n / 2
        dy = (y - cy + n / 2) % n - n / 2
        dy = dy + dx * dx * rng.uniform(-0.0016, 0.0016)
        dx, dy = dx + warp[0], dy + warp[1]
        u = (dx * np.cos(a) + dy * np.sin(a)) / long
        v = (-dx * np.sin(a) + dy * np.cos(a)) / wide
        inside = smooth(1 - np.sqrt(np.abs(u) ** 2.6 + np.abs(v) ** 2.6), 0, 0.45)
        blade = height.mean() + rng.uniform(-0.9, 0.9) + 1.5 * v + 0.6 * u + 0.5 * smooth(v, 0.4, 1.0)
        height = height + (blade - height) * inside * 0.72
    height = blur(height, 1.1) + 0.10 * noise(rng, n, n, 1.1, 1.1) + 0.12 * noise(rng, n, n, 3, 3)
    return pack(height, 0.07 * noise(rng, n, n, 40, 40), 0.24)


def hammered():
    # Beaten metal: every blow a shallow bowl, the ridges where the bowls meet.
    n = 768
    rng = np.random.default_rng(8)
    y, x = np.mgrid[0:n, 0:n].astype(float)
    points = []
    while len(points) < 190:
        p = rng.uniform(0, n, 2)
        if all(np.hypot(*((p - q + n / 2) % n - n / 2)) > 41 for q in points):
            points.append(p)
    height = np.full((n, n), 1e9)
    for px, py in points:
        dx = (x - px + n / 2) % n - n / 2
        dy = (y - py + n / 2) % n - n / 2
        height = np.minimum(height, (dx * dx + dy * dy) * rng.uniform(0.9, 1.15) / 75)
    return pack(blur(height, 2.6), np.zeros((n, n)), 0.95, step=2)


TEXTURES = {"damask": damask, "linen": linen, "herringbone": herringbone, "fluted": fluted, "plaster": plaster, "hammered": hammered}


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--sheet", help="also draw every tile lit from the top left, repeated, to this picture")
    args = args.parse_args()
    lit = []
    for key, draw in TEXTURES.items():
        planes = draw()
        _, h, w = planes.shape
        squeeze = zlib.compressobj(9, zlib.DEFLATED, -15)
        data = squeeze.compress(w.to_bytes(2, "big") + h.to_bytes(2, "big") + planes.tobytes()) + squeeze.flush()
        for folder in OUT:
            folder.mkdir(parents=True, exist_ok=True)
            (folder / key).write_bytes(data)
        print(f"{key}: {w}x{h}, {len(data)} bytes, mean slope {planes[0].mean() - 128:.2f} {planes[1].mean() - 128:.2f}")
        p = (planes.astype(float) - 128) / 127
        s = p[0] * -0.4 + p[1] * -0.9 + p[2]
        tile = np.clip(120 + 95 * s, 0, 255).astype(np.uint8)
        lit.append(np.tile(tile, (-(-960 // h), -(-960 // w)))[:960, :960])
    if args.sheet:
        rows = [np.concatenate(lit[i : i + 3], 1) for i in (0, 3)]
        Image.fromarray(np.concatenate(rows, 0)).save(args.sheet)


if __name__ == "__main__":
    main()
