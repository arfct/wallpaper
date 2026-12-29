# /// script
# requires-python = ">=3.11"
# dependencies = ["fonttools", "pillow", "resvg_py"]
# ///
"""Makes the Android and web icons from the Apple one.

    uv run .artifact/src/icon.py

`Wallpaper.icon` is made in Icon Composer, and its two layers are the source: the
core motif, and the exterior around it. This writes Android's adaptive icon, the
web's icons, and `icon.svg` here, which `../icon.png` is rendered from.
"""
import re
from pathlib import Path

import resvg_py
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.svgLib.path import parse_path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SIZE = 256  # The layers' square.
TOP = -16  # Where the exterior is cut off.
# How far the pattern goes before it repeats: a half drop.
REPEATS = [(x, y) for i in (-1, 0, 1) for x, y in ((144 * i, 216 * j) for j in (-2, -1, 0, 1, 2)) if (x // 144 + y // 216) % 2 == 0 and (x, y) != (0, 0)]
# From top to bottom of the square, as Icon Composer lights the layers on iOS.
CORE, EXTERIOR = ("#1C1C1C", "#6E6E6E"), ("#5C5C5C", "#D6D6D6")


def layer(name):
    return re.findall(r'<path d="([^"]+)"', (ROOT / f"apple/Wallpaper/Wallpaper.icon/Assets/Wallpaper {name}.svg").read_text())


def bounds(d):
    pen = BoundsPen(None)
    parse_path(d, pen)
    return pen.bounds


def moved(d, by=(0, 0), scale=1.0, places=2):
    pen = SVGPathPen(None, ntos=lambda v: f"{round(v, places) + 0:g}" if abs(v) < 1e4 else str(round(v, places)))
    parse_path(d, TransformPen(pen, (scale, 0, 0, scale, by[0] * scale, by[1] * scale)))
    return pen.getCommands()


def around(core, exterior, low, high):
    """The exterior, carried on by the pattern's repeats to a window from `low` to `high`."""
    # The shapes at the layer's top edge are cut off there. A repeat of a whole one takes the place of each.
    exterior = [d for d in exterior if abs(bounds(d)[1] - TOP) > 0.01]
    kept, seen = [], [bounds(d) for d in core]
    for by in [(0, 0), *REPEATS]:
        for d in exterior if by == (0, 0) else core + exterior:
            b = tuple(v + by[i % 2] for i, v in enumerate(bounds(d)))
            if b[2] <= low or b[3] <= low or b[0] >= high or b[1] >= high: continue
            if any(max(abs(p - q) for p, q in zip(b, s)) < 1.5 for s in seen): continue
            seen.append(b)
            kept.append((d, by))
    return kept


def svg(core, exterior, box=f"0 0 {SIZE} {SIZE}"):
    fade = lambda name, ends: f'<linearGradient id="{name}" x1="0" y1="0" x2="0" y2="{SIZE}" gradientUnits="userSpaceOnUse"><stop stop-color="{ends[0]}"/><stop offset="1" stop-color="{ends[1]}"/></linearGradient>'
    path = lambda name, pieces: f'<path fill="url(#{name})" fill-rule="evenodd" d="{"".join(pieces)}"/>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{box}"><defs>{fade("a", EXTERIOR)}{fade("b", CORE)}</defs>'
            f'<path fill="#fff" d="M0 0H{SIZE}V{SIZE}H0Z"/>{path("a", (moved(d, by) for d, by in exterior))}{path("b", (moved(d) for d in core))}</svg>\n')


def android(core, exterior):
    """An adaptive icon is 108 across and shows the middle 72, which is the square."""
    res = ROOT / "android/app/src/main/res"
    scale, start = 72 / SIZE, 18 * SIZE / 72
    place = lambda d, by=(0, 0): moved(d, (by[0] + start, by[1] + start), scale)
    note = "<!-- Made from Wallpaper.icon by .artifact/src/icon.py. -->\n"
    head = '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">\n'

    def write(name, *layers):
        lines = "".join(f'    <path {fill} android:fillType="evenOdd" android:pathData="{d}" />\n' for fill, pieces in layers for d in pieces)
        (res / f"drawable/{name}.xml").write_text(f"{note}{head}{lines}</vector>\n")

    inner, outer = [place(d) for d in core], [place(d, by) for d, by in exterior]
    write("ic_launcher_background", ('android:fillColor="#FFF"', ["M0,0H108V108H0Z"]), ('android:fillColor="@color/icon_exterior"', outer))
    write("ic_launcher_foreground", ('android:fillColor="@color/icon_core"', inner))
    # The system tints this by its alpha.
    write("ic_launcher_monochrome", ('android:fillColor="#000" android:fillAlpha="0.35"', outer), ('android:fillColor="#000"', inner))
    (res / "color").mkdir(exist_ok=True)
    for name, ends in (("core", CORE), ("exterior", EXTERIOR)):
        (res / f"color/icon_{name}.xml").write_text(
            f'{note}<gradient xmlns:android="http://schemas.android.com/apk/res/android" android:type="linear" android:startX="0" android:startY="18" android:endX="0" android:endY="90"\n'
            f'    android:startColor="{ends[0]}" android:endColor="{ends[1]}" />\n')


def main():
    core, exterior = layer("core"), layer("exterior")
    whole = svg(core, around(core, exterior, 0, SIZE))
    (ROOT / ".artifact/src/icon.svg").write_text(whole)
    # A browser's tab shows its icon 16 across, where the exterior is only a blur.
    tab = svg(core, [], "12 3 232 232")
    for path, drawing, size in ((".artifact/icon.png", whole, 1024), ("web/public/icon-180.png", whole, 180), ("web/public/icon-96.png", tab, 96)):
        (ROOT / path).write_bytes(bytes(resvg_py.svg_to_bytes(svg_string=drawing, width=size, height=size)))
    # The catalogue wants the app icon without an alpha channel.
    with Image.open(ROOT / ".artifact/icon.png") as icon:
        icon.convert("RGB").save(ROOT / ".artifact/icon.png", optimize=True)
    android(core, around(core, exterior, -SIZE / 4, SIZE * 5 / 4))


if __name__ == "__main__":
    main()
