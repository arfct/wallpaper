# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "shapely"]
# ///
"""Draws the app icon: the app's own damask, in black and white.

    uv run .artifact/src/icon.py

The figure is a palmette inside an ogee, repeated at a half drop, as the
Damask texture's is, with fewer and heavier leaves so it reads small. Writes
the Mac's `Wallpaper.icon`, Android's adaptive icon and `icon.svg` here, which
is rendered to `../icon.png`.
"""
import json
from pathlib import Path

import numpy as np
from shapely import affinity
from shapely.geometry import MultiPolygon, Point, Polygon, box
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[2]
RISE = 1.5  # The repeat's height, in its widths.


def bezier(p, n=40):
    t = np.linspace(0, 1, n)[:, None]
    a, b, c, d = (np.array(q, float) for q in p)
    return (1 - t) ** 3 * a + 3 * t * (1 - t) ** 2 * b + 3 * t * t * (1 - t) * c + t**3 * d


def ribbon(spine, width):
    d = np.gradient(spine, axis=0)
    n = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(*d.T), 1e-9)[:, None]
    w = np.array([width(t) for t in np.linspace(0, 1, len(spine))])[:, None]
    return Polygon(np.concatenate([spine + n * w, (spine - n * w)[::-1]])).buffer(0)


class Ink:
    """One motif, drawn on its right half and mirrored; each shape adds to it or cuts from it."""

    def __init__(self):
        self.on = Polygon()

    def add(self, shape, cut=False):
        both = unary_union([shape, affinity.scale(shape, -1, 1, origin=(0, 0))])
        self.on = self.on.difference(both) if cut else self.on.union(both)


def bud(wide, foot, top):
    t = np.linspace(0.001, 0.999, 50)
    x = wide * np.sin(np.pi * t**0.72) ** 0.9
    y = foot + (top - foot) * t
    return Polygon(np.concatenate([np.stack([x, y], 1), np.stack([-x, y], 1)[::-1]])).buffer(0)


def lobe(at, angle, long, wide, curl=0.0):
    """A petal, widest near its round tip."""
    a, b = np.radians(angle), np.radians(angle + curl)
    p0 = np.array(at, float)
    p1 = p0 + long * 0.5 * np.array([np.cos(a), np.sin(a)])
    p3 = p1 + long * 0.5 * np.array([np.cos(b), np.sin(b)])
    spine = bezier((p0, p0 + (p1 - p0) * 0.7, p1 + (p3 - p1) * 0.3, p3), 60)
    return ribbon(spine, lambda t: wide * (0.16 + 0.84 * t**1.25) * np.sqrt(max(0.0, 1 - max(0.0, (t - 0.72) / 0.28) ** 2)))


def scroll(middle, radius, start, turns, wide, eye, inner=0.3):
    """A volute that winds in from `radius` to a round eye, thinning a little on the way."""
    t = np.linspace(0, 1, 160)
    a = np.radians(start) + turns * 2 * np.pi * t
    r = radius * (1 - (1 - inner) * t**0.85)
    spine = np.stack([middle[0] + r * np.cos(a), middle[1] + r * np.sin(a)], 1)
    return unary_union([ribbon(spine, lambda u: wide * (1 - 0.35 * u)), Point(*spine[-1]).buffer(eye)])


def motif():
    ink = Ink()
    gap = 0.013

    def lay(shape):
        ink.add(shape.buffer(gap), cut=True)
        ink.add(shape)

    # The ogee: a band that parts around each motif, beaded where it is widest.
    ys = np.linspace(-RISE / 2, RISE / 2, 240)
    ogee = lambda y: 0.25 + 0.215 * np.cos(2 * np.pi * y / RISE)
    ink.add(ribbon(np.stack([ogee(ys), ys], 1), lambda t: 0.017))
    for y, r in ((0.0, 0.034), (0.085, 0.026), (-0.085, 0.026), (0.16, 0.020), (-0.16, 0.020)):
        ink.add(Point(ogee(y), y).buffer(r))
    # The volutes the palmette stands on, with a leaf off the back of each.
    lay(lobe((0.03, -0.36), 12, 0.31, 0.042, 62))
    lay(scroll((0.135, -0.175), 0.108, 235, 0.98, 0.024, 0.036))
    lay(ribbon(bezier(((0.0, -0.40), (0.02, -0.33), (0.045, -0.29), (0.075, -0.262))), lambda t: 0.030 - 0.007 * t))
    # The foot: a drop between two small lobes.
    lay(lobe((0.0, -0.36), -42, 0.15, 0.034, 40))
    lay(lobe((0.0, -0.36), -90, 0.20, 0.044))
    # The palmette: rounded lobes in a fan, the outer ones turned down.
    for angle, long, wide, curl in ((2, 0.30, 0.050, -34), (27, 0.335, 0.056, -20), (50, 0.365, 0.058, -10), (71, 0.40, 0.056, -4)):
        lay(lobe((0.0, -0.06), angle, long, wide, curl))
    lay(lobe((0.0, -0.06), 90, 0.50, 0.056))
    # The heart, of nested petals.
    for wide, foot, top, cut in ((0.108, -0.150, 0.190, True), (0.095, -0.137, 0.175, False), (0.066, -0.108, 0.125, True), (0.042, -0.085, 0.080, False)):
        ink.add(bud(wide, foot, top), cut=cut)
    return ink.on


def field(side, middle, size=1024, span=1.0):
    """The pattern where a window `side` repeats wide, centred `middle` above a motif's middle, fills `size`."""
    one, reach = motif(), side * span / 2
    tiles = [affinity.translate(one, x, y) for i in range(-4, 5) for j in (0, 1) for x, y in ((i + j / 2, RISE * (k + j / 2)) for k in range(-3, 4))]
    window = box(-reach, middle - reach, reach, middle + reach)
    seen = unary_union([t for t in tiles if t.intersects(window)]).intersection(window)
    k = size / (2 * reach)
    seen = affinity.affine_transform(seen, [k, 0, 0, -k, reach * k, (middle + reach) * k])
    return seen.simplify(size / 5000)


def paths(shape, places=1):
    """One path for each piece, holes and all."""
    pieces = shape.geoms if isinstance(shape, MultiPolygon) else [g for g in getattr(shape, "geoms", [shape]) if isinstance(g, Polygon)]
    ring = lambda r: "M" + "L".join(f"{x:.{places}f},{y:.{places}f}" for x, y in list(r.coords)[:-1]) + "Z"
    return ["".join(ring(r) for r in (p.exterior, *p.interiors)) for p in pieces if p.area > 1e-3]


def svg(shape, ink="#fff", ground=None, size=1024):
    back = f'<path fill="{ground}" d="M0 0H{size}V{size}H0Z"/>' if ground else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">{back}<path fill="{ink}" fill-rule="evenodd" d="{"".join(paths(shape))}"/></svg>\n'


SIDE, MIDDLE = 1.18, -0.05


def main():
    whole = field(SIDE, MIDDLE)
    (Path(__file__).parent / "icon.svg").write_text(svg(whole, "#000", "#fff"))

    mac = ROOT / "apple/Wallpaper/Wallpaper.icon"
    (mac / "Assets").mkdir(parents=True, exist_ok=True)
    (mac / "Assets/damask.svg").write_text(svg(whole, "#000"))
    white, black = "srgb:1.00000,1.00000,1.00000,1.00000", "srgb:0.00000,0.00000,0.00000,1.00000"
    light = [{"appearance": a, "value": {"solid": white}} for a in ("dark", "tinted")]
    layer = {"fill-specializations": [{"value": {"solid": black}}, *light], "glass": False, "image-name": "damask.svg", "name": "damask"}
    (mac / "icon.json").write_text(json.dumps({
        "fill-specializations": [{"value": {"solid": white}}, {"appearance": "dark", "value": {"solid": black}}],
        "groups": [{"layers": [layer], "shadow": {"kind": "none", "opacity": 0.5}, "translucency": {"enabled": False, "value": 0.5}}],
        "supported-platforms": {"squares": ["macOS"]},
    }, indent=2) + "\n")

    # Android shows the middle 72 of an adaptive icon's 108; the pattern runs on past it.
    res = ROOT / "android/app/src/main/res"
    lines = "".join(f'    <path android:fillColor="#000" android:fillType="evenOdd" android:pathData="{d}" />\n' for d in paths(field(SIDE, MIDDLE, 108, 1.5), 2))
    vector = '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">'
    (res / "drawable/ic_launcher_foreground.xml").write_text(f"<!-- The damask, drawn by .artifact/src/icon.py. -->\n{vector}\n{lines}</vector>\n")


if __name__ == "__main__":
    main()
