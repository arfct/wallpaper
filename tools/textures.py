# /// script
# requires-python = ">=3.11"
# dependencies = ["fonttools", "numpy", "pillow"]
# ///
"""Takes Damask's outlines, Linen's threads and Mosaic's shades from `tools/sources`.

    uv run tools/textures.py

It writes the same three files where Android and Apple's kits read them. The
kits draw the surfaces from them, and every other texture from its own
shapes, in `WallpaperSurface.kt` and `WallpaperSurface.swift`.
"""
import re
from pathlib import Path

import numpy as np
from fontTools.pens.recordingPen import RecordingPen
from fontTools.svgLib.path import parse_path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCES = Path(__file__).resolve().parent / "sources"
OUT = [
    ROOT / "android/wallpaper-core/src/main/resources/com/artifact/wallpaper/core/textures",
    ROOT / "apple/WallpaperKit/Sources/WallpaperKit/Textures",
]


def damask():
    """`sources/damask.svg`: the pattern's shapes, whole and once each. They repeat every 100 by 150, and again half a
    repeat across and down.

    One outline a line, as an SVG path of M, L, C and Z, in 200ths of the tile's width: the figure for one of the two
    halves. Where outlines lie inside each other, the figure is inside an odd number of them."""
    # What puts the middle of a figure where the kits have the middle of the screen, three quarters down the tile.
    lower = 85.75
    lines = []
    for shape in re.findall(r'<path[^>]* d="([^"]+)"', (SOURCES / "damask.svg").read_text()):
        pen = RecordingPen()
        parse_path(shape, pen)
        for step, points in pen.value:
            letter = {"moveTo": "M", "lineTo": "L", "curveTo": "C", "closePath": "Z"}[step]
            if letter == "M":
                lines.append([])
            lines[-1].append(" ".join([letter] + [f"{round(v, 2) + 0.0:g}" for x, y in points for v in (x * 2, y * 2 + lower)]))
    return "\n".join(" ".join(line) for line in lines) + "\n"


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
