/**
 * The surfaces with no pattern to them, drawn without a tile: seeded glass,
 * plaster, beaten metal, mosaic and linen. Each shape comes from a seed and its place
 * on a sheet with no edges, whose 0, 0 is the middle of the screen, so any part
 * of the sheet can be drawn by itself and none of it repeats. All three
 * platforms draw the same numbers, so a change to one is made to the others.
 */
import mosaicFile from '@textures/mosaic?raw';
import { clamp } from './color';
import { type Row, roll, smooth } from './surface';

/** Part of the sheet, in pixels from the middle of the screen, at `scale` pixels a point. */
export interface Area {
  left: number;
  top: number;
  w: number;
  h: number;
  scale: number;
}

/** An area's rows, by their pixel down from the middle of the screen. */
export type Sheet = (y: number) => Row;

/** The `i`th seed of `seed`'s, a whole number. */
const branch = (seed: number, i: number): number => Math.floor(roll(seed, i) * 4294967296) | 0;

/** A number from 0 up to 1 for the place `i` across and `j` down. */
const spot = (seed: number, i: number, j: number): number => roll(branch(seed, j), i);

/** The cells of `side` points that come within `reach` of a stretch from `from` to `to`. */
const cells = (from: number, to: number, side: number, reach = 0): [number, number] => [
  Math.floor((from - reach) / side),
  Math.floor((to + reach) / side),
];

/** The area's edges in points: left, right, top and bottom. */
const edges = ({ left, top, w, h, scale }: Area): [number, number, number, number] => [
  left / scale,
  (left + w) / scale,
  top / scale,
  (top + h) / scale,
];

/** Smooth noise, about -2 to 2, from knots `pitch` points apart: a row `y` points down, by the pixel. */
function noise(seed: number, pitch: number, { left, w, scale }: Area): (y: number) => Float64Array {
  const first = Math.floor((left + 0.5) / scale / pitch) - 1;
  const count = Math.floor((left + w - 0.5) / scale / pitch) + 3 - first;
  // The shares of the four knots around a place `f` of the way from the second to the third.
  const end = (f: number) => (f * f * f) / 6;
  const inner = (f: number) => (4 - 6 * f * f + 3 * f * f * f) / 6;
  return (y) => {
    const at = y / pitch;
    const j = Math.floor(at);
    const f = at - j;
    const down = [end(1 - f), inner(f), inner(1 - f), end(f)];
    const knots = new Float64Array(count);
    for (let k = 0; k < 4; k++) {
      const line = branch(seed, j - 1 + k);
      for (let i = 0; i < count; i++) knots[i] += (roll(line, first + i) * 2 - 1) * 3.6 * down[k];
    }
    const out = new Float64Array(w);
    for (let x = 0; x < w; x++) {
      const at = (left + x + 0.5) / scale / pitch;
      const i = Math.floor(at);
      const f = at - i;
      const k = i - 1 - first;
      const before = knots[k] * end(1 - f) + knots[k + 1] * inner(f);
      out[x] = before + knots[k + 2] * inner(1 - f) + knots[k + 3] * end(f);
    }
    return out;
  };
}

/** Calls `body` with each pixel of a row whose middle is from `least` to `most` points right of `x`, and how far right it is. */
function near(
  x: number,
  least: number,
  most: number,
  { left, w, scale }: Area,
  body: (i: number, right: number) => void,
) {
  const from = Math.max(Math.ceil((x + least) * scale - 0.5), left);
  const to = Math.min(Math.floor((x + most) * scale - 0.5), left + w - 1);
  for (let i = from; i <= to; i++) body(i - left, (i + 0.5) / scale - x);
}

/** `shapes` by the bands of 16 points they come into, in order, so a row looks at few. */
function banded<T extends { y: number }>(shapes: T[], reach: (shape: T) => number) {
  const bands = new Map<number, T[]>();
  for (const shape of shapes) {
    const [from, to] = cells(shape.y, shape.y, 16, reach(shape));
    for (let band = from; band <= to; band++) {
      const kept = bands.get(band);
      if (kept) kept.push(shape);
      else bands.set(band, [shape]);
    }
  }
  return (y: number): T[] => bands.get(Math.floor(y / 16)) ?? [];
}

/** Keeps what `make` gives for each cell. */
function kept<T>(make: (i: number, j: number) => T): (i: number, j: number) => T {
  const all = new Map<string, T>();
  return (i, j) => {
    const key = `${i} ${j}`;
    let made = all.get(key);
    if (made === undefined) {
      made = make(i, j);
      all.set(key, made);
    }
    return made;
  };
}

/** What `of` gives for each cell of `side` points within `reach` of the area, row by row. */
function over<T>(area: Area, side: number, reach: number, of: (i: number, j: number) => T[]): T[] {
  const [left, right, top, bottom] = edges(area);
  const [fromX, toX] = cells(left, right, side, reach);
  const [fromY, toY] = cells(top, bottom, side, reach);
  const out: T[] = [];
  for (let j = fromY; j <= toY; j++) for (let i = fromX; i <= toX; i++) out.push(...of(i, j));
  return out;
}

const blank = (w: number): Row => ({ height: new Float64Array(w), sheen: new Float64Array(w) });

interface Bubble {
  x: number;
  y: number;
  wide: number;
  tall: number;
  rank: number;
}

/** The bubbles, the longest first: a cell's side, with four tries in each, then half a bubble's length and how many times as long as wide it is. */
const BUBBLES = [
  { side: 149.6, least: 7, most: 12.5, round: 2.3, thin: 4.2 },
  { side: 69.5, least: 3.2, most: 6.5, round: 1.7, thin: 4.4 },
  { side: 40.8, least: 1.4, most: 3, round: 1.3, thin: 2.9 },
  { side: 24.1, least: 0.45, most: 1.1, round: 1, thin: 1.5 },
];

const apart = (a: Bubble, b: Bubble): boolean => {
  const dx = (a.x - b.x) / (a.wide + b.wide + 1.2);
  const dy = (a.y - b.y) / (a.tall + b.tall + 1.2);
  return dx * dx + dy * dy > 1;
};

/** Every bubble that comes into the area. One gives way to any longer kind's, and to a try of its own kind with a lower rank. */
export function bubbles(area: Area): Bubble[] {
  const tries = BUBBLES.map(({ side, least, most, round, thin }, k) =>
    kept((i, j) =>
      Array.from({ length: 4 }, (_, n): Bubble => {
        const r = (what: number) => spot(410 + k * 40 + n * 10 + what, i, j);
        const tall = least + (most - least) * r(2) * r(3);
        const wide = tall / (round + (thin - round) * r(4));
        return { x: (i + r(0)) * side, y: (j + r(1)) * side, wide, tall, rank: r(5) };
      }),
    ),
  );
  /** Whether `one` is clear of all of kind `k` that `of` gives. */
  const clear = (one: Bubble, k: number, of: (i: number, j: number) => Bubble[]) => {
    const { side, most } = BUBBLES[k];
    const reach = one.tall + most + 1.2;
    const [fromX, toX] = cells(one.x, one.x, side, reach);
    const [fromY, toY] = cells(one.y, one.y, side, reach);
    for (let j = fromY; j <= toY; j++) {
      for (let i = fromX; i <= toX; i++) {
        if (!of(i, j).every((other) => apart(one, other))) return false;
      }
    }
    return true;
  };
  const stand: ((i: number, j: number) => Bubble[])[] = [];
  BUBBLES.forEach((_, k) => {
    stand.push(
      kept((i, j) =>
        tries[k](i, j).filter(
          (one) =>
            clear(one, k, (a, b) => tries[k](a, b).filter((other) => other.rank < one.rank)) &&
            stand.slice(0, k).every((of, longer) => clear(one, longer, of)),
        ),
      ),
    );
  });
  return BUBBLES.flatMap(({ side, most }, k) => over(area, side, most + 1, stand[k]));
}

/** Seeded glass: air bubbles drawn out along the sheet like seeds, the small ones still round. */
export function seeded(area: Area): Sheet {
  const { w, scale } = area;
  const at = banded(bubbles(area), ({ tall }) => tall + 1 / scale);
  const wave = noise(46, 240 / 7, area);
  return (line) => {
    const y = (line + 0.5) / scale;
    const row = blank(w);
    const aim = { x: new Float64Array(w), y: new Float64Array(w) };
    row.aim = aim;
    const waves = wave(y);
    for (let x = 0; x < w; x++) row.height[x] = 0.9 * waves[x];
    for (const { x, y: center, wide, tall } of at(y)) {
      const v = (y - center) / tall;
      if (Math.abs(v) >= 1 + 1 / (tall * scale)) continue;
      near(x, -wide - 1 / scale, wide + 1 / scale, area, (i, right) => {
        const u = right / wide;
        const r = Math.sqrt(u * u + v * v);
        const a = u / wide;
        const b = v / tall;
        const fall = Math.sqrt(a * a + b * b);
        if (fall === 0) return;
        // The rim turns light back like a mirror, wider on a large bubble. It gathers light from all round, so it is never quite dark.
        const deep = ((1 - r) * r) / fall;
        const rim = 1 - smooth(deep, 0.25, 0.85 + 0.06 * wide);
        const cover = clamp(deep * scale + 0.5);
        const edge = (cover * rim * 0.6) / fall;
        // The air inside bends light outward like a lens, so each side of a bubble shows what is past that
        // side, more of it further from the middle. A long one bends as a round one would, so it turns
        // from end to end too. Past that is a dim band, whose light stays in the glass.
        const inside = cover * (1 - rim);
        aim.x[i] += 0.75 * inside * u + edge * a;
        aim.y[i] += 0.75 * inside * v + edge * b;
        row.sheen[i] += cover * rim * 0.6 + inside * (0.04 - 0.16 * smooth(r, 0.2, 0.9));
      });
    }
    return row;
  };
}

/** A cell of plaster is this many points, with four strokes in each. */
const STROKES = 46;

/** Trowelled plaster: broad overlapping strokes, each a plane with a lip, over fine grit. */
export function plaster(area: Area): Sheet {
  const { left, w, scale } = area;
  // The furthest a stroke reaches: its half length and half width at a slant, its bend and the warp.
  const strokes = over(area, STROKES, 110, (i, j) =>
    Array.from({ length: 4 }, (_, n) => {
      const r = (what: number) => spot(510 + n * 10 + what, i, j);
      const angle = r(2) * Math.PI;
      const long = 31 + 47 * r(3);
      const wide = 11.5 + 16.5 * r(4);
      const bend = (r(5) - 0.5) * 0.0062;
      const cosine = Math.cos(angle);
      const sine = Math.sin(angle);
      const slack = 8 + Math.abs(bend) * long * long;
      return {
        x: (i + r(0)) * STROKES,
        y: (j + r(1)) * STROKES,
        cosine,
        sine,
        long,
        wide,
        bend,
        base: (r(6) - 0.5) * 0.94,
        rank: r(7),
        slack,
        reachX: Math.abs(cosine) * long + Math.abs(sine) * wide + slack,
        reachY: Math.abs(sine) * long + Math.abs(cosine) * wide + slack,
      };
    }),
  ).sort((a, b) => a.rank - b.rank);
  const at = banded(strokes, ({ reachY }) => reachY);
  const [ground, sheen] = [noise(52, 37.5, area), noise(55, 37.5, area)];
  const [warpX, warpY] = [noise(53, 20, area), noise(54, 20, area)];
  const [grit, dust] = [noise(56, 300 / 110, area), noise(57, 1, area)];
  return (line) => {
    const y = (line + 0.5) / scale;
    const row = blank(w);
    const [groundRow, sheenRow, across, along] = [ground(y), sheen(y), warpX(y), warpY(y)];
    const [gritRow, dustRow] = [grit(y), dust(y)];
    const { height } = row;
    for (let x = 0; x < w; x++) {
      row.height[x] = 0.42 * groundRow[x];
      row.sheen[x] = 0.07 * sheenRow[x];
    }
    for (const s of at(y)) {
      const down = y - s.y;
      if (Math.abs(down) >= s.reachY) continue;
      // Where the row crosses the stroke, from side to side and from end to end.
      const side = [
        (down * s.cosine - s.wide - s.slack) / s.sine,
        (down * s.cosine + s.wide + s.slack) / s.sine,
      ];
      const ends = [
        (-down * s.sine - s.long - s.slack) / s.cosine,
        (-down * s.sine + s.long + s.slack) / s.cosine,
      ];
      const least = Math.max(-s.reachX, Math.min(side[0], side[1]), Math.min(ends[0], ends[1]));
      const most = Math.min(s.reachX, Math.max(side[0], side[1]), Math.max(ends[0], ends[1]));
      // A loop of its own, not `near`: most of the drawing time is here.
      const { x: middle, cosine, sine, long, wide, bend, base } = s;
      const from = Math.max(Math.ceil((middle + least) * scale - 0.5), left);
      const to = Math.min(Math.floor((middle + most) * scale - 0.5), left + w - 1);
      for (let n = from; n <= to; n++) {
        const i = n - left;
        const right = (n + 0.5) / scale - middle;
        const dx = right + 3.6 * across[i];
        const dy = down + right * right * bend + 3.6 * along[i];
        const v = (dy * cosine - dx * sine) / wide;
        if (v >= 1 || v <= -1) continue;
        const u = (dx * cosine + dy * sine) / long;
        if (u >= 1 || u <= -1) continue;
        const away = u * u * Math.sqrt(Math.abs(u)) + v * v * Math.sqrt(Math.abs(v));
        if (away >= 1) continue;
        const inside = smooth(1 - Math.sqrt(away), 0, 0.45);
        const lip = v > 0.4 ? 0.26 * smooth(v, 0.4, 1) : 0;
        const blade = base + 0.78 * v + 0.31 * u + lip;
        height[i] += (blade - height[i]) * inside * 0.72;
      }
    }
    for (let x = 0; x < w; x++) row.height[x] += 0.055 * gritRow[x] + 0.03 * dustRow[x];
    return row;
  };
}

interface Blow {
  x: number;
  y: number;
  r: number;
}

/** A cell of beaten metal is this many points, more than the least between two blows, and is struck at this many times. */
const BLOWS = { side: 40, tries: 107, apart: 19.5 } as const;

/** Every blow that comes into the area. The cells are struck in four turns, no two of a turn side by side, so what a cell holds depends on its neighbors alone. */
export function blows(area: Area): Blow[] {
  const { side, tries } = BLOWS;
  const turn = (i: number, j: number) => (i & 1) + 2 * (j & 1);
  const struck: (i: number, j: number) => Blow[] = kept((i, j) => {
    const mine = turn(i, j);
    const around: Blow[] = [];
    for (let b = j - 1; b <= j + 1; b++) {
      for (let a = i - 1; a <= i + 1; a++) if (turn(a, b) < mine) around.push(...struck(a, b));
    }
    const out: Blow[] = [];
    const [acrosses, downs, sizes] = [61, 62, 63].map((seed) => branch(branch(seed, j), i));
    for (let n = 0; n < tries; n++) {
      const x = (i + roll(acrosses, n)) * side;
      const y = (j + roll(downs, n)) * side;
      // Nearer than two of them are wide, so some meet and some leave the sheet between.
      const clear = (other: Blow) => {
        const dx = x - other.x;
        const dy = y - other.y;
        return dx * dx + dy * dy > BLOWS.apart * BLOWS.apart;
      };
      if (around.every(clear) && out.every(clear)) {
        out.push({ x, y, r: 12.5 + 3.5 * (roll(sizes, n) - 0.5) });
      }
    }
    return out;
  });
  return over(area, side, 15, struck);
}

/** Beaten metal: round blows into a flat sheet. One alone keeps its round edge, and two that meet share a straight ridge. */
export function hammered(area: Area): Sheet {
  // As far as its rounded rim goes.
  const reach = ({ r }: Blow) => r * 1.05;
  const at = banded(blows(area), reach);
  return (line) => {
    const y = (line + 0.5) / area.scale;
    const row = blank(area.w);
    for (const blow of at(y)) {
      const down = y - blow.y;
      if (Math.abs(down) >= reach(blow)) continue;
      near(blow.x, -reach(blow), reach(blow), area, (i, right) => {
        const bowl = 3.4 * ((right * right + down * down) / (blow.r * blow.r) - 1);
        const level = Math.max(0.3 - Math.abs(bowl - row.height[i]), 0);
        row.height[i] = Math.min(bowl, row.height[i]) - (level * level) / 1.2;
      });
    }
    return row;
  };
}

/** The shades of the picture the mosaic is from, -1 to 1. Neighbors in it are no more alike than any two, so a square takes any of them. */
let shades: number[] | undefined;

/** Squares of 3 points, each its own shade, with a dark line of 1 between. */
export function mosaic({ left, w, scale }: Area): Sheet {
  shades ??= (mosaicFile.match(/[0-9a-f]{2}/gi) ?? []).map(
    (pair) => (Number.parseInt(pair, 16) - 128) / 127,
  );
  const all = shades;
  return (line) => {
    const y = (line + 0.5) / scale;
    const row = blank(w);
    const j = Math.floor(y / 4);
    const v = y - j * 4;
    const edgeY = Math.min(v, 3 - v);
    const seeds = branch(71, j);
    for (let x = 0; x < w; x++) {
      const at = (left + x + 0.5) / scale;
      const i = Math.floor(at / 4);
      const u = at - i * 4;
      const edge = Math.min(u, 3 - u, edgeY);
      const shade = all[Math.floor(roll(seeds, i) * all.length)];
      row.height[x] = 0.45 * smooth(edge, -0.3, 0.3);
      row.sheen[x] = -1 + (shade + 1) * clamp(edge * scale + 0.5);
    }
    return row;
  };
}

/** A number around 0 of spread 1, most often near 0: the four bytes of the whole number `v` added. */
const bell = (v: number): number =>
  ((v & 255) + ((v >>> 8) & 255) + ((v >>> 16) & 255) + (v >>> 24) - 510) / 147.8;

/**
 * Linen, as Quicksilver for iOS weaves it. A thread is half a point wide and keeps one lightness from a knot
 * to the next, 7.5 to 16.5 points on, but for a slope of 2 points after the knot. A fiber is half as wide,
 * fainter, and has a new lightness every half a point to a point with no slope between. `threads` and
 * `fibers` are the shares of the cloth's spread, squared, that each way's have where a pixel is one thread
 * wide, and `lift` the share of a thread's that it has its whole length. The cloth's spread is 1 there:
 * `height` and `sheen` are what that is worth, fitted to the 250 threads each way this replaces.
 */
const LINEN = {
  threads: 0.46,
  fibers: 0.04,
  lift: 0.05,
  height: 0.048,
  sheen: 0.29,
} as const;

/** A knot of the thread `knots`: a bell leaning a little to the light side. */
const knotted = (knots: number, knot: number): number => {
  const v = bell(branch(knots, knot));
  return v + 0.05 * (v * v - 1);
};

/**
 * One way's threads, or its fibers if `fine`, each `wide` points and side by side from the middle of the
 * screen: those under the pixels `from` to `to`, at `scale` pixels a point. Each has the seed of its knots,
 * how many points apart they are, where along it the first is, and what its lightness is worth.
 */
function lanes(seed: number, wide: number, fine: boolean, from: number, to: number, scale: number) {
  // A pixel in lanes, and how many lanes one can lie over.
  const pixel = 1 / (scale * wide);
  const taps = Math.ceil(pixel) + 1;
  const first = Math.floor(from * pixel);
  const count = Math.floor(to * pixel) + taps - first;
  const [knots, apart, phase, gain, lift] = [0, 1, 2, 3, 4].map(() => new Float64Array(count));
  for (let i = 0; i < count; i++) {
    const key = branch(seed, first + i);
    knots[i] = branch(key, 0);
    phase[i] = roll(key, 2);
    // From 0.55 to 1.45: some are plain and some slubby. The mean square of that is 1.0675.
    const lively = (0.55 + 0.9 * roll(key, 3)) / Math.sqrt(1.0675);
    if (fine) {
      apart[i] = 0.5 + 0.5 * roll(key, 1);
      // A lightness is drawn evenly from -1 to 1, of mean square a third, and a pixel as wide as a thread is two fibers.
      gain[i] = lively * Math.sqrt(LINEN.fibers * 6);
    } else {
      apart[i] = 7.5 + 9 * roll(key, 1);
      // A slope between two knots keeps two thirds of their spread, which is made up for here.
      const kept = 1 - 2 / (3 * apart[i]);
      gain[i] = lively * Math.sqrt((LINEN.threads * (1 - LINEN.lift)) / kept);
      lift[i] = bell(branch(key, 4)) * Math.sqrt(LINEN.threads * LINEN.lift);
    }
  }
  /** The lightness of lane `i`, `place` knots along it. */
  const light = (i: number, place: number): number => {
    const knot = Math.floor(place);
    if (fine) return (roll(knots[i], knot) * 2 - 1) * gain[i];
    const before = knotted(knots[i], knot);
    const rise = knotted(knots[i], knot + 1) - before;
    return lift[i] + (before + rise * Math.min(((place - knot) * apart[i]) / 2, 1)) * gain[i];
  };
  return {
    count,
    taps,
    /** The lightness of every lane, `at` points along them. */
    lights(at: number): Float64Array {
      const out = new Float64Array(count);
      for (let i = 0; i < count; i++) out[i] = light(i, phase[i] + at / apart[i]);
      return out;
    },
    /** Calls `body` with each lane the pixel `at` lies over, and the share of the pixel that is on it. */
    under(at: number, body: (i: number, share: number) => void) {
      const lane = Math.floor(at * pixel);
      for (let k = 0; k < taps; k++) {
        const low = Math.max((lane + k) / pixel, at);
        const high = Math.min((lane + k + 1) / pixel, at + 1);
        if (high > low) body(lane + k - first, high - low);
      }
    },
    /** Adds `share` of lane `i`'s lightness to `out`, a row of pixels whose middles are `at` points along it. */
    add(i: number, share: number, at: Float64Array, out: Float64Array) {
      const [start, space] = [phase[i], apart[i]];
      let knot = Number.NaN;
      let level = 0;
      // The lightness between this pixel's knot and the next, and how far the pixel is up the slope between them.
      let [before, rise, slope] = [0, 0, 0];
      for (let x = 0; x < out.length; x++) {
        const place = start + at[x] / space;
        if (Math.floor(place) !== knot) {
          knot = Math.floor(place);
          if (fine) level = share * (roll(knots[i], knot) * 2 - 1) * gain[i];
          else {
            before = knotted(knots[i], knot);
            rise = knotted(knots[i], knot + 1) - before;
            level = share * (lift[i] + (before + rise) * gain[i]);
            slope = 1;
          }
        }
        if (slope > 0) {
          const along = ((place - knot) * space) / 2;
          if (along < 1) {
            out[x] += share * (lift[i] + (before + rise * along) * gain[i]);
            continue;
          }
          slope = 0;
        }
        out[x] += level;
      }
    },
  };
}

/** Fine linen woven from a seed: threads down and across, each lighter and darker along its length, and the fibers they are spun from. A pixel is the mean of the cloth under it. */
export function linen({ left, top, w, h, scale }: Area): Sheet {
  // The threads and fibers that run down, and each pixel's first of them and its share on each it lies over.
  const down = [false, true].map((fine) => {
    const way = lanes(fine ? 83 : 81, fine ? 0.25 : 0.5, fine, left, left + w - 1, scale);
    const first = new Int32Array(w).fill(-1);
    const shares = new Float64Array(w * way.taps);
    for (let x = 0; x < w; x++) {
      way.under(left + x, (i, share) => {
        if (first[x] < 0) first[x] = i;
        shares[x * way.taps + i - first[x]] = share;
      });
    }
    return { ...way, first, shares };
  });
  const across = [false, true].map((fine) =>
    lanes(fine ? 84 : 82, fine ? 0.25 : 0.5, fine, top, top + h - 1, scale),
  );
  // How high a thread stands: round, once there are pixels enough to show it.
  const round = 0.16 * smooth(scale, 4, 8);
  const high = (at: number) => {
    const d = at - Math.floor(at) - 0.5;
    return round * (1 - 4 * d * d);
  };
  // The middle of each pixel of a row, in points.
  const middles = Float64Array.from({ length: w }, (_, x) => (left + x + 0.5) / scale);
  return (line) => {
    const y = (line + 0.5) / scale;
    const row = blank(w);
    const light = row.sheen;
    for (const { lights, taps, first, shares } of down) {
      const all = lights(y);
      for (let x = 0; x < w; x++) {
        for (let k = 0; k < taps; k++) light[x] += shares[x * taps + k] * all[first[x] + k];
      }
    }
    for (const way of across) way.under(line, (i, share) => way.add(i, share, middles, light));
    const up = high(y * 2);
    for (let x = 0; x < w; x++) {
      const crown = round > 0 ? high(middles[x] * 2) + up : 0;
      row.height[x] = LINEN.height * light[x] + crown;
      row.sheen[x] = LINEN.sheen * light[x];
    }
    return row;
  };
}

/** The textures that never repeat. Every other one is a tile. */
export const SHEETS = { seeded, plaster, hammered, mosaic, linen };
export const isSheet = (kind: string): kind is keyof typeof SHEETS => Object.hasOwn(SHEETS, kind);
