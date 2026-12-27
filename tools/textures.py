# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "scipy", "pillow", "potracer"]
# ///
"""Takes Damask's outlines, Linen's threads and Mosaic's shades from the pictures in `tools/sources`.

    uv run tools/textures.py

It writes the same three files where Android and Apple's kits read them. The
kits draw the surfaces from them, and every other texture from its own
shapes, in `WallpaperSurface.kt` and `WallpaperSurface.swift`. It takes a
minute or two.
"""
from pathlib import Path

import numpy as np
import potrace
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SOURCES = Path(__file__).resolve().parent / "sources"
OUT = [
    ROOT / "android/wallpaper-core/src/main/resources/com/artifact/wallpaper/core/textures",
    ROOT / "apple/WallpaperKit/Sources/WallpaperKit/Textures",
]


def damask():
    """`sources/damask.jpeg`: a black figure on a gray ground, under a vignette. Its pattern repeats every 200 by 300
    pixels, and again half a repeat across and down.

    One outline a line, as an SVG path of M, L, C and Z in those pixels: the figure for one of the two halves. Where
    outlines lie inside each other, the figure is inside an odd number of them."""
    w, h, z = 200, 300, 8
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
    large = ndimage.zoom(total / count, z, order=3, mode="grid-wrap", grid_mode=True)
    # The figure is the same on its left and right, so the two are averaged too, and its axis put at the edge.
    turn = min(range(40), key=lambda s: np.abs(large - np.roll(large[:, ::-1], s, 1)).mean())
    large = (large + np.roll(large[:, ::-1], turn, 1)) / 2
    soft = ndimage.gaussian_filter(large, 0.3 * z, mode="wrap")
    # Sharpened, so the light veins between the leaves stay open.
    soft += 0.6 * (soft - ndimage.gaussian_filter(large, 2.2 * z, mode="wrap"))
    soft = ndimage.shift(soft, (0, -(turn - 1) / 2), order=1, mode="grid-wrap")
    lines = []
    for curve in potrace.Bitmap(np.tile(soft < 0.42, (3, 3))).trace(turdsize=int(1.2 * z * z), alphamax=1.0, opttolerance=0.5):
        points = [[(curve.start_point.x, curve.start_point.y)]]
        points += [[(p.x, p.y) for p in ((s.c, s.end_point) if s.is_corner else (s.c1, s.c2, s.end_point))] for s in curve.segments]
        every = np.array([p for piece in points for p in piece])
        x, y = (every.min(0) + every.max(0)) / 2 / z
        # Those in the middle copy's left half; the rest are these again.
        if not (w <= x + 1e-6 < 1.5 * w and h <= y < 2 * h):
            continue
        text = [[" ".join(f"{round(v / z - side, 2) + 0.0:g}" for v, side in zip(p, (w, h))) for p in piece] for piece in points]
        lines.append(" ".join(["M " + text[0][0]] + [f"L {p[0]} L {p[1]}" if len(p) == 2 else "C " + " ".join(p) for p in text[1:]] + ["Z"]))
    return "\n".join(lines) + "\n"


def linen():
    """`sources/linen.png`: Quicksilver for iOS's linen, 250 threads each way, one a pixel.

    The picture as threads lying over each other, each with its own lightness at 25 places along it, a smooth curve
    between: 250 lines for the threads down, then 250 for those across, two hex digits a place, 80 the middle."""
    n, k = 250, 25
    gray = np.asarray(Image.open(SOURCES / "linen.png").convert("RGB"), float).mean(2)
    gray -= gray.mean()
    # What each place gives each pixel along a thread, as `along` in the kits has it.
    at = (np.arange(n) + 0.5) / n * k
    i = np.floor(at).astype(int)
    f, g = at - i, 1 - at + i
    curve = np.zeros((n, k))
    for step, part in zip((-1, 0, 1, 2), (g**3 / 6, (4 - 6 * f**2 + 3 * f**3) / 6, (4 - 6 * g**2 + 3 * g**3) / 6, f**3 / 6)):
        np.add.at(curve, (np.arange(n), (i + step) % k), part)
    fit = np.linalg.solve(curve.T @ curve + 1e-3 * np.eye(k), curve.T)
    down, across = np.zeros((k, n)), np.zeros((n, k))
    for _ in range(200):
        down = fit @ (gray - across @ curve.T)
        across = (gray - curve @ down) @ fit.T
    kept = 1 - ((gray - curve @ down - across @ curve.T) ** 2).mean() / (gray**2).mean()
    print(f"linen keeps {kept:.0%} of the picture's variation")
    threads = np.concatenate([down.T, across])
    return "\n".join(bytes(row).hex() for row in np.clip(128 + threads * 7, 1, 255).round().astype(np.uint8)) + "\n"


def mosaic():
    """`sources/mosaic.png`: squares of 3 pixels in even random grays, with a dark line of 1 between.

    64 lines of 64 squares, each its shade as two hex digits, 80 the middle one."""
    cells = 64
    gray = np.asarray(Image.open(SOURCES / "mosaic.png").convert("L"), float)
    n = len(gray) // 4
    squares = np.median(gray.reshape(n, 4, n, 4)[:, :3, :, :3], (1, 3))[:cells, :cells]
    lightness = np.cbrt(((squares / 255 + 0.055) / 1.055) ** 2.4)
    # At a depth of 0.6 the squares differ about as much as the picture's do.
    shades = np.clip(128 + 127 * (lightness - lightness.mean()) / 0.1, 1, 255).round().astype(np.uint8)
    return "\n".join(bytes(row).hex() for row in shades) + "\n"


if __name__ == "__main__":
    for name, draw in {"damask": damask, "linen": linen, "mosaic": mosaic}.items():
        text = draw()
        for folder in OUT:
            folder.mkdir(parents=True, exist_ok=True)
            (folder / name).write_text(text)
        print(f"{name}: {len(text.splitlines())} lines, {len(text)} bytes")
