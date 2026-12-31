/**
 * Draws a texture's surface at any scale, from shapes measured in points:
 * outlines, threads, bowls and bubbles. A port of Android's
 * `WallpaperSurface.kt`; all three draw the same numbers, so a change to one
 * is made to the others.
 */
import damaskFile from '@textures/damask?raw';
import linenFile from '@textures/linen?raw';
import { clamp } from './color';
import { isSheet, SHEETS } from './scatter';
import { KINDS, type Kind, type Shape, type Tile } from './texture';

/**
 * One row of a surface: each pixel's height in points, and how much it catches
 * the light itself. A pixel takes its light from the way its slope faces. One
 * that shows light from elsewhere, as glass bends it or metal throws it back,
 * adds that way as its aim, across and down, each -1 to 1.
 */
export interface Row {
  height: Float64Array;
  sheen: Float64Array;
  aim?: { x: Float64Array; y: Float64Array };
}

/** A surface's rows, by their place down the tile in points. */
type Surface = (y: number) => Row;

/** The pixels a point that every surface is drawn at, at least; a smaller picture is their mean. */
const LEAST = 2.5;

/** Draws a texture's surface: one tile that wraps, or as much as shows of one that never repeats, the middle of the screen in its middle. */
export function drawTile({ kind, w, h, scale }: Shape): Tile {
  const { across, down, slope } = KINDS[kind];
  if (isSheet(kind)) {
    const k = Math.max(Math.ceil(LEAST / scale), 1);
    const [left, top] = [-Math.floor(w / 2) * k, -Math.floor(h / 2) * k];
    // A pixel more all round, for the slopes at its edges.
    const area = { left: left - 1, top: top - 1, w: w * k + 2, h: h * k + 2, scale: scale * k };
    const draw = SHEETS[kind](area);
    return normals(w, h, k, [scale * k, scale * k], slope, (y) => draw(top + y), 1);
  }
  const k = Math.max(Math.ceil((LEAST * across) / w), 1);
  const fh = h * k;
  const sx = (w * k) / across;
  const sy = fh / down;
  const draw = SURFACES[kind](w * k, sx);
  return normals(w, h, k, [sx, sy], slope, (y) => draw((((y + fh) % fh) + 0.5) / sy), 0);
}

/** The normals of a surface `w` by `h`, each the mean of `k` by `k`, from its `row`s, which have `pad` pixels more at each side or else wrap. */
function normals(
  w: number,
  h: number,
  k: number,
  [sx, sy]: [number, number],
  slope: number,
  row: (y: number) => Row,
  pad: number,
): Tile {
  const values = new Float32Array(w * h * 3);
  const mean = 1 / (k * k);
  const n = w * k + 2 * pad;
  let above = row(-1);
  let here = row(0);
  for (let y = 0; y < h * k; y++) {
    const below = row(y + 1);
    const line = Math.floor(y / k) * w;
    for (let i = pad; i < n - pad; i++) {
      const left = here.height[i === 0 ? n - 1 : i - 1];
      const right = here.height[i === n - 1 ? 0 : i + 1];
      const nx = (((left - right) / 2) * sx) / slope;
      const ny = (((above.height[i] - below.height[i]) / 2) * sy) / slope;
      // Steeper than the scale bends over, not clipped, so an edge keeps its direction.
      const bend = mean / Math.sqrt(1 + nx * nx + ny * ny);
      const p = (line + Math.floor((i - pad) / k)) * 3;
      const ax = nx * bend + (here.aim?.x[i] ?? 0) * mean;
      const ay = ny * bend + (here.aim?.y[i] ?? 0) * mean;
      // No pixel leans further than all the way.
      const most = Math.max(Math.sqrt(ax * ax + ay * ay) / mean, 1);
      values[p] += ax / most;
      values[p + 1] += ay / most;
      values[p + 2] += clamp(here.sheen[i], -1, 1) * mean;
    }
    above = here;
    here = below;
  }
  return { w, h, values };
}

// Parts

const blank = (w: number, height = 0): Row => ({
  height: new Float64Array(w).fill(height),
  sheen: new Float64Array(w),
});

/** A number from 0 up to 1, the `n`th of `seed`'s, the same on every platform. */
export function roll(seed: number, n: number): number {
  let v = Math.imul(n, 0x9e3779b9) ^ Math.imul(seed, 0x85ebca6b);
  v = Math.imul(v ^ (v >>> 16), 0x7feb352d);
  v = Math.imul(v ^ (v >>> 15), 0x846ca68b);
  return ((v ^ (v >>> 16)) >>> 0) / 4294967296;
}

export function smooth(v: number, from: number, to: number): number {
  const t = clamp((v - from) / (to - from));
  return t * t * (3 - 2 * t);
}

/** `knots`, wrapping, `at` knots from the first, by a cubic B-spline. */
function spline(
  knots: ArrayLike<number>,
  at: number,
  offset = 0,
  stride = 1,
  n = knots.length,
): number {
  const i = Math.floor(at);
  const f = at - i;
  const g = 1 - f;
  const knot = (j: number) => knots[offset + ((i + j + n) % n) * stride];
  const near = knot(-1) * ((g * g * g) / 6) + knot(0) * ((4 - 6 * f * f + 3 * f * f * f) / 6);
  return near + knot(1) * ((4 - 6 * g * g + 3 * g * g * g) / 6) + knot(2) * ((f * f * f) / 6);
}

/** `knots`, wrapping, `u` of the way along, 0 to 1. */
const along = (knots: ArrayLike<number>, u: number) => spline(knots, u * knots.length);

/** Calls `body` with each pixel of a row whose middle is within `reach` of `x`, the tile wrapping, and how far right of `x` it is. */
function near(
  x: number,
  reach: number,
  w: number,
  scale: number,
  body: (i: number, right: number) => void,
) {
  const to = Math.floor((x + reach) * scale - 0.5);
  for (let i = Math.ceil((x - reach) * scale - 0.5); i <= to; i++) {
    body(((i % w) + w) % w, (i + 0.5) / scale - x);
  }
}

/** Pairs of hex digits as -1 to 1, 80 the middle. */
const levels = (line: string): number[] =>
  (line.match(/../g) ?? []).map((pair) => (Number.parseInt(pair, 16) - 128) / 127);

const once = <T>(make: () => T): (() => T) => {
  let made: T | undefined;
  return () => {
    made ??= make();
    return made;
  };
};

// The surfaces

/** The figure's outlines, as straight pieces four numbers each, in points. Half of them are in the file: the rest are half a tile across and down. */
const figure = once(() => {
  const unit = KINDS.damask.across / 200;
  const out: number[] = [];
  for (const line of damaskFile.split('\n')) {
    const words = line.split(' ').filter(Boolean);
    let i = 0;
    let [x, y, startX, startY] = [0, 0, 0, 0];
    const number = (at: number) => Number(words[at]) * unit;
    const go = (toX: number, toY: number) => {
      out.push(x, y, toX, toY);
      [x, y] = [toX, toY];
    };
    while (i < words.length) {
      if (words[i] === 'M') {
        [x, y] = [number(i + 1), number(i + 2)];
        [startX, startY] = [x, y];
        i += 3;
      } else if (words[i] === 'L') {
        go(number(i + 1), number(i + 2));
        i += 3;
      } else if (words[i] === 'C') {
        const [ax, ay] = [x, y];
        const [x1, y1, x2, y2, bx, by] = [1, 2, 3, 4, 5, 6].map((k) => number(i + k));
        // As many pieces as keep each within a hundredth of a point of the curve.
        const bend = Math.max(
          Math.abs(ax - 2 * x1 + x2) + Math.abs(ay - 2 * y1 + y2),
          Math.abs(x1 - 2 * x2 + bx) + Math.abs(y1 - 2 * y2 + by),
        );
        const pieces = Math.max(Math.ceil(Math.sqrt(bend * 75)), 1);
        for (let p = 1; p <= pieces; p++) {
          const t = p / pieces;
          const u = 1 - t;
          const [a, b, c, d] = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t];
          go(a * ax + b * x1 + c * x2 + d * bx, a * ay + b * y1 + c * y2 + d * by);
        }
        i += 7;
      } else {
        if (x !== startX || y !== startY) go(startX, startY);
        i += 1;
      }
    }
  }
  return out;
});

/** Raised like flock: a round shoulder to a level top, its pile darker than the satin ground. */
function damask(w: number, scale: number): Surface {
  const { across, down } = KINDS.damask;
  const lines = figure();
  const reach = 4.5;
  // The pieces that come near each of 64 bands of the tile, so a row looks at few.
  const bands = 64;
  const pieces: number[][] = Array.from({ length: bands }, () => []);
  for (let i = 0; i < lines.length; i += 4) {
    for (const half of [0, 0.5]) {
      const [dx, dy] = [half * across, half * down];
      const [ax, ay, bx, by] = [
        lines[i] + dx,
        lines[i + 1] + dy,
        lines[i + 2] + dx,
        lines[i + 3] + dy,
      ];
      const from = Math.floor(((Math.min(ay, by) - reach) / down) * bands);
      const to = Math.floor(((Math.max(ay, by) + reach) / down) * bands);
      for (let band = from; band <= to; band++) {
        // Moved to the copy of the tile the band is in.
        const moved = Math.floor(band / bands) * down;
        pieces[((band % bands) + bands) % bands].push(ax, ay - moved, bx, by - moved);
      }
    }
  }
  return (y) => {
    const far = new Float64Array(w).fill(reach * reach);
    const turns = new Uint8Array(w + 1);
    let crossed = 0;
    const band = pieces[Math.min(Math.floor((y / down) * bands), bands - 1)];
    for (let p = 0; p < band.length; p += 4) {
      const [ax, ay, bx, by] = [band[p], band[p + 1], band[p + 2], band[p + 3]];
      if (ay <= y !== by <= y) {
        // The outline crosses the row here: every pixel to the right is on its other side.
        const x = ax + ((bx - ax) * (y - ay)) / (by - ay);
        const first = Math.ceil(x * scale - 0.5);
        const copy = Math.floor(first / w);
        turns[first - copy * w] ^= 1;
        crossed += copy;
      }
      const gap = Math.max(Math.min(ay, by) - y, y - Math.max(ay, by), 0);
      if (gap >= reach) continue;
      const [dx, dy] = [bx - ax, by - ay];
      const long = dx * dx + dy * dy;
      const side = Math.sqrt(reach * reach - gap * gap);
      const middle = (ax + bx) / 2;
      const py = y - ay;
      near(middle, Math.abs(dx) / 2 + side, w, scale, (i, right) => {
        const px = middle + right - ax;
        const t = long > 0 ? clamp((px * dx + py * dy) / long) : 0;
        const ex = px - t * dx;
        const ey = py - t * dy;
        const d = ex * ex + ey * ey;
        if (d < far[i]) far[i] = d;
      });
    }
    const row = blank(w);
    // An outline that crosses in another copy of the tile turns this whole row over.
    let inside = crossed & 1;
    for (let i = 0; i < w; i++) {
      inside ^= turns[i];
      const d = inside ? Math.sqrt(far[i]) : -Math.sqrt(far[i]);
      row.height[i] = 1.6 * (1 - Math.exp(-Math.max(d, 0) / 0.95)) + 0.32 * smooth(d, -0.45, 0.45);
      row.sheen[i] = 0.16 - 0.76 * clamp(d * scale + 0.5);
    }
    return row;
  };
}

/** Linen's threads, 250 down and then 250 across: how light each is, at 25 places along it. */
const threads = once(() => linenFile.trim().split('\n').map(levels));

/** Fine linen, each thread lighter and darker along its length, the two ways laid over each other. */
function linen(w: number, scale: number): Surface {
  const { across } = KINDS.linen;
  const all = threads();
  const n = all.length / 2;
  const pitch = across / n;
  const pixel = 1 / (scale * pitch);
  /** The two threads a pixel at `at` threads lies on, and its share on the second. */
  const lies = (at: number): [number, number, number] => {
    const edge = Math.floor(at + 0.5);
    return [(edge - 1 + n) % n, edge % n, clamp((at - edge) / pixel + 0.5)];
  };
  /** How high a thread stands there: round, once there are pixels enough to show it. */
  const round = 0.16 * smooth(scale, 4, 8);
  const high = (at: number) => {
    const d = at - Math.floor(at) - 0.5;
    return round * (1 - 4 * d * d);
  };
  return (y) => {
    const row = blank(w);
    const warp = Float64Array.from({ length: n }, (_, i) => along(all[i], y / across));
    const [above, below, part] = lies(y / pitch);
    const up = high(y / pitch);
    for (let x = 0; x < w; x++) {
      const at = (x + 0.5) / scale;
      const [left, right, share] = lies(at / pitch);
      const down = warp[left] + (warp[right] - warp[left]) * share;
      const first = along(all[n + above], at / across);
      const second = along(all[n + below], at / across);
      const light = down + first + (second - first) * part;
      row.height[x] = 0.25 * light + high(at / pitch) + up;
      row.sheen[x] = 1.4 * light;
    }
    return row;
  };
}

/** Twill that turns every column: diagonal cords, mirrored, the columns half a cord apart so the chevrons' points break. */
function herringbone(w: number, scale: number): Surface {
  const column = 20;
  const pitch = 5;
  return (y) => {
    const row = blank(w);
    for (let x = 0; x < w; x++) {
      const u = ((x + 0.5) / scale) % (2 * column);
      const first = u < column;
      const way = first ? u : 2 * column - u;
      const c = Math.cos((Math.PI * (way + y + (first ? 0 : pitch / 2))) / pitch);
      const cord = Math.sqrt(c * c + 0.01);
      // Each cord is of strands, wound across it.
      const strand = Math.cos((2 * Math.PI * (way - y)) / 2.5);
      // Each column dips to the seam between them.
      const seam = Math.min(way, column - way);
      row.height[x] = 1.3 * Math.sqrt(cord) + 0.07 * strand - 0.7 * (1 - smooth(seam, 0, 0.8));
      row.sheen[x] = first ? 0.13 : -0.13;
    }
    return row;
  };
}

/** Reeded glass: round ribs side by side with a narrow groove between. */
function reeded(w: number, scale: number): Surface {
  const pitch = 18;
  const row = blank(w);
  for (let x = 0; x < w; x++) {
    const u = ((((x + 0.5) / scale) % pitch) / pitch) * 2 - 1;
    row.height[x] = 5.6 * Math.sqrt(1 - 0.92 * u * u);
  }
  return () => row;
}

const SURFACES: Record<
  Exclude<Kind, keyof typeof SHEETS>,
  (w: number, scale: number) => Surface
> = {
  damask,
  linen,
  herringbone,
  reeded,
};
