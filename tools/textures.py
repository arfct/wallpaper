# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "scipy", "pillow"]
# ///
"""Draws the wallpaper's textures and writes them where Android and the Mac read them.

    uv run tools/textures.py [--sheet sheet.png]

Damask and Mosaic are taken from the pictures in `tools/sources`, and the rest
are drawn. Each texture is one tile, first made as a height, then kept as the normals of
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
from PIL import Image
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


# --- taken from pictures ----------------------------------------------------


SOURCES = Path(__file__).resolve().parent / "sources"


def damask():
    """`sources/damask.jpeg`: a black figure on a gray ground, under a vignette. Its pattern repeats every 200 by 300
    pixels, and again half a repeat across and down."""
    w, h, scale = 200, 300, 3
    gray = np.asarray(Image.open(SOURCES / "damask.jpeg").convert("L"), float)
    # The ground's own brightness around each pixel, which takes the vignette out.
    ground = ndimage.zoom(ndimage.gaussian_filter(ndimage.percentile_filter(gray[::2, ::2], 85, size=(75, 50)), 20), 2, order=1)
    use = ground > 14
    use[:12] = use[-12:] = False
    use[:, :12] = use[:, -12:] = False
    y, x = np.nonzero(use)
    light = np.clip(gray / np.maximum(ground, 4), 0, 1.6)[y, x]
    # Every copy of the pattern, averaged: 34 or more for each pixel, so the JPEG's noise goes and the edges stay.
    total, count = np.zeros((h, w)), np.zeros((h, w))
    for dy, dx in ((0, 0), (h // 2, w // 2)):
        at = (y + dy) % h, (x + dx) % w
        np.add.at(total, at, light)
        np.add.at(count, at, 1)
    figure = 1 - smooth(ndimage.zoom(total / count, scale, order=3, mode="grid-wrap", grid_mode=True), 0.22, 0.62)
    w, h = w * scale, h * scale
    inside = ndimage.distance_transform_edt(np.tile(figure, (3, 3)) > 0.5)[h : 2 * h, w : 2 * w]
    # Raised like flock: a round shoulder to a level top, its pile darker than the satin ground, as in the picture.
    height = blur(5.0 * (1 - np.exp(-inside / 3.0)) + figure, 1.0)
    return pack(height, 0.16 - 0.76 * figure, 1.0)


def mosaic():
    """`sources/mosaic.png`: squares of 3 pixels in even random grays, with a dark line of 1 between."""
    cells, size = 64, 8
    gray = np.asarray(Image.open(SOURCES / "mosaic.png").convert("L"), float)
    n = len(gray) // 4
    squares = np.median(gray.reshape(n, 4, n, 4)[:, :3, :, :3], (1, 3))[:cells, :cells]
    lightness = lambda v: np.cbrt(((v / 255 + 0.055) / 1.055) ** 2.4)
    middle = lightness(squares).mean()
    y, x = np.mgrid[0 : cells * size, 0 : cells * size] % size
    square = ((x < 6) & (y < 6)).astype(float)
    shade = np.where(square > 0, np.kron(lightness(squares), np.ones((size, size))), lightness(7.0))
    # At a depth of 0.6 the squares differ about as much as the picture's do.
    return pack(blur(square, 0.6) * 0.9, (shade - middle) / 0.1, 1.0)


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


TEXTURES = {"damask": damask, "linen": linen, "herringbone": herringbone, "fluted": fluted, "plaster": plaster, "hammered": hammered, "mosaic": mosaic}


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
        lit += [np.zeros((960, 960), np.uint8)] * (-len(lit) % 4)
        rows = [np.concatenate(lit[i : i + 4], 1) for i in range(0, len(lit), 4)]
        Image.fromarray(np.concatenate(rows, 0)).save(args.sheet)


if __name__ == "__main__":
    main()
