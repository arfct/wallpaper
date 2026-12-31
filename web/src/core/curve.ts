/**
 * The sheet the wallpaper is on, bent into part of a cylinder or a ball and
 * seen from straight in front. Its texture or photo bends with it. A bulge's
 * middle is at the screen and its edges fall away, and the pattern closes up
 * toward them. A hollow's edges are at the screen and its middle is further off,
 * so the pattern is smallest there. Bent all the way, either is at a right angle
 * to the screen where it ends, and a bulge's pattern closes up without limit.
 * The gradient is the light on it, and stays on the screen.
 */
import type { Soft } from './blur';
import { clamp } from './color';

/** Bent from top to bottom, from side to side, every way as a ball, or both ways at once as a pillow, whose lines stay straight. */
export const AXES = ['vertical', 'horizontal', 'spherical', 'pillow'] as const;
/** `amount` is -1, hollow, to 1, bulging. */
export interface Curve {
  axis: (typeof AXES)[number];
  amount: number;
}

/**
 * How far away the sheet is seen from, in halves of the screen along the bend.
 * A hollow is near, so that its middle recedes. A bulge is seen from too far to
 * matter, or its edges would be hidden before they reached a right angle, but
 * its lines along the bend still bow as from `FAR`.
 */
const NEAR = 1;
const FAR = 3;
/** The most pixels a photo is scaled up to for a bend: Safari's canvases hold little more. */
const PHOTO_AREA = 16e6;

/** A curve's cylinder or ball, in halves of the screen along the bend. */
export interface Bend {
  axis: Curve['axis'];
  /** 1 for a bulge, -1 for a hollow. */
  way: number;
  radius: number;
  /** One over how far away it is seen from. */
  eye: number;
  /** The same for how the lines along the bend bow. */
  bow: number;
  /** The cosine of the sheet's turn where it is at the screen. */
  level: number;
  /** The most of the sheet that shows, in halves of the screen: a photo is scaled by it to reach the edges. */
  zoom: number;
}

export function bendOf(curve?: Curve): Bend | undefined {
  if (!curve || Math.abs(curve.amount) < 0.005) return undefined;
  const { axis } = curve;
  const way = Math.sign(curve.amount);
  const share = Math.abs(clamp(curve.amount, -1, 1));
  const turn = (share * Math.PI) / 2;
  const eye = way > 0 ? 0 : 1 / NEAR;
  const bow = 1 / (way > 0 ? FAR : NEAR);
  const level = way > 0 ? 1 : Math.cos(turn);
  // The radius that puts that turn at the screen's edge.
  const radius = 1 / (Math.sin(turn) - way * (level - Math.cos(turn)) * eye);
  const bend = { axis, way, radius, eye, bow, level };
  // A cylinder's own lines show the most where they are furthest off.
  const wide =
    axis === 'spherical' || axis === 'pillow' ? 1 : Math.max(meets(bend, 0)[1], meets(bend, 1)[1]);
  return { ...bend, zoom: Math.max(radius * turn, wide) };
}

/** The pixels of the sheet that show, across and down, in a picture `w` by `h`. */
export function shows(curve: Curve | undefined, w: number, h: number): [number, number] {
  const bend = bendOf(curve);
  if (!bend) return [w, h];
  if (bend.axis === 'spherical' || bend.axis === 'pillow') return [w * bend.zoom, h * bend.zoom];
  const along = meets(bend, 1)[0];
  const wide = Math.max(meets(bend, 0)[1], meets(bend, 1)[1]);
  return bend.axis === 'vertical' ? [w * wide, h * along] : [w * along, h * wide];
}

/** Where a line of the screen `p` along the bend, -1 to 1, meets the sheet: how far along the sheet that is, how much wider the sheet's own lines are there, and its lean. */
export function meets(
  { way, radius, eye, bow, level }: Omit<Bend, 'zoom'>,
  p: number,
): [number, number, number] {
  const a = way * p * eye;
  const turn =
    Math.asin(clamp((p / radius + a * level) / Math.sqrt(1 + a * a), -1, 1)) - Math.atan(a);
  return [radius * turn, 1 + way * radius * (level - Math.cos(turn)) * bow, way * Math.sin(turn)];
}

/** A place on the sheet in pixels from its middle, and its lean across and down. */
export type Spot = [x: number, y: number, leanX: number, leanY: number];
/** A pixel's most reads each way, where the pattern closes up. */
const TAPS = 64;
/** The pieces a ball's bend is kept in. */
const PIECES = 2048;

/** What finds the `Spot` at a place on a picture `w` by `h`, in pixels from its corner. */
export function sheet(curve: Curve | undefined, w: number, h: number) {
  const bend = bendOf(curve);
  if (!bend) return undefined;
  if (bend.axis === 'pillow') {
    let last = Number.NaN;
    let met: [number, number, number] = [0, 1, 0];
    return (x: number, y: number, out: Spot) => {
      if (y !== last) met = meets(bend, (2 * y) / h - 1);
      last = y;
      const [across, , leanX] = meets(bend, (2 * x) / w - 1);
      const [down, , leanY] = met;
      out[0] = (across * w) / 2;
      out[1] = (down * h) / 2;
      // The two slopes together, as one lean.
      const both = Math.sqrt(Math.max(1 - (leanX * leanY) ** 2, 1e-9));
      out[2] = (leanX * Math.sqrt(Math.max(1 - leanY * leanY, 0))) / both;
      out[3] = (leanY * Math.sqrt(Math.max(1 - leanX * leanX, 0))) / both;
    };
  }
  if (bend.axis !== 'spherical') {
    const down = bend.axis === 'vertical';
    const half = (down ? h : w) / 2;
    // Every pixel of a line shares its place along the bend.
    let last = Number.NaN;
    let met: [number, number, number] = [0, 1, 0];
    return (x: number, y: number, out: Spot) => {
      const p = (down ? y : x) / half - 1;
      if (p !== last) met = meets(bend, p);
      last = p;
      const along = met[0] * half;
      out[0] = down ? (x - w / 2) * met[1] : along;
      out[1] = down ? along : (y - h / 2) * met[1];
      out[2] = down ? 0 : met[2];
      out[3] = down ? met[2] : 0;
    };
  }
  // By how far in from the edge a place is, as a circle's height: even there the bend is smooth in it.
  const grow = new Float64Array(PIECES + 2);
  const tilt = new Float64Array(PIECES + 2);
  for (let i = 0; i <= PIECES; i++) {
    const r = Math.max(Math.sqrt(1 - (i / PIECES) ** 2), 1e-4);
    const [s, , l] = meets(bend, r);
    grow[i] = s / r;
    tilt[i] = l / r;
  }
  return (x: number, y: number, out: Spot) => {
    const u = clamp((2 * x) / w - 1, -1, 1);
    const v = clamp((2 * y) / h - 1, -1, 1);
    // The screen's square is drawn out to a circle, whose rim is all four edges.
    const c = Math.sqrt((1 - u * u) * (1 - v * v)) * PIECES;
    const i = c | 0;
    const g = grow[i] + (grow[i + 1] - grow[i]) * (c - i);
    const l = tilt[i] + (tilt[i + 1] - tilt[i]) * (c - i);
    out[0] = (u * g * w) / 2;
    out[1] = (v * g * h) / 2;
    out[2] = l * u * Math.sqrt(1 - (v * v) / 2);
    out[3] = l * v * Math.sqrt(1 - (u * u) / 2);
  };
}
export type Sheet = NonNullable<ReturnType<typeof sheet>>;

/**
 * Reads a picture `pw` by `ph` with `n` numbers a pixel at a screen's pixel on
 * `on`: the mean over the part of the sheet that pixel holds. `midX` and `midY`
 * are the picture's place at the sheet's middle, and `scale` its pixels to the
 * sheet's. It wraps, or turns back at its edges.
 */
export function reader(
  on: Sheet,
  picture: { values: ArrayLike<number>; w: number; h: number; n: number },
  at: { midX: number; midY: number; scale: number; wraps: boolean },
) {
  const { values, w: pw, h: ph, n } = picture;
  const { midX, midY, scale, wraps } = at;
  const inside = (i: number, size: number) => {
    if (i >= 0 && i < size) return i;
    if (wraps) return ((i % size) + size) % size;
    const turn = ((i % (2 * size)) + 2 * size) % (2 * size);
    return turn < size ? turn : 2 * size - 1 - turn;
  };
  const a: Spot = [0, 0, 0, 0];
  /** How many reads the sheet between two places takes. */
  const reads = (ax: number, ay: number, bx: number, by: number) => {
    const [dx, dy] = [bx - ax, by - ay];
    return clamp(Math.ceil(Math.sqrt(dx * dx + dy * dy) * scale - 0.01), 1, TAPS);
  };
  // A pixel's right side is the next one's left, and its bottom the top of the one below, so each is found once.
  let nextX = Number.NaN;
  let nextY = Number.NaN;
  let sideX = 0;
  let sideY = 0;
  const rows: number[] = [];
  const topX: number[] = [];
  const topY: number[] = [];
  return (x: number, y: number, out: { [k: number]: number }, count: number) => {
    if (x !== nextX || y !== nextY) {
      on(x, y + 0.5, a);
      sideX = a[0];
      sideY = a[1];
    }
    on(x + 1, y + 0.5, a);
    const across = reads(sideX, sideY, a[0], a[1]);
    sideX = a[0];
    sideY = a[1];
    nextX = x + 1;
    nextY = y;
    if (rows[x] !== y) {
      on(x + 0.5, y, a);
      topX[x] = a[0];
      topY[x] = a[1];
    }
    on(x + 0.5, y + 1, a);
    const down = reads(topX[x], topY[x], a[0], a[1]);
    topX[x] = a[0];
    topY[x] = a[1];
    rows[x] = y + 1;
    const taps = across * down;
    for (let k = 0; k < count; k++) out[k] = 0;
    for (let tap = 0; tap < taps; tap++) {
      on(x + ((tap % across) + 0.5) / across, y + (((tap / across) | 0) + 0.5) / down, a);
      const px = midX + a[0] * scale - 0.5;
      const py = midY + a[1] * scale - 0.5;
      const x0 = Math.floor(px);
      const y0 = Math.floor(py);
      const fx = px - x0;
      const fy = py - y0;
      const l = inside(x0, pw);
      const r = inside(x0 + 1, pw);
      const t = inside(y0, ph) * pw;
      const d = inside(y0 + 1, ph) * pw;
      for (let k = 0; k < count; k++) {
        const top = values[(t + l) * n + k] * (1 - fx) + values[(t + r) * n + k] * fx;
        const bottom = values[(d + l) * n + k] * (1 - fx) + values[(d + r) * n + k] * fx;
        out[k] += (top * (1 - fy) + bottom * fy) / taps;
      }
    }
  };
}

/** The pixels a photo is needed at, to show `curve` in a picture `w` by `h`. */
export function needs(curve: Curve | undefined, w: number, h: number): [number, number] {
  const most = Math.max(Math.sqrt(PHOTO_AREA / (w * h)), 1);
  const zoom = Math.min(bendOf(curve)?.zoom ?? 1, most);
  return [Math.ceil(w * zoom), Math.ceil(h * zoom)];
}

/** A photo at the size it `needs`, laid on the sheet, or seen through what `on` finds instead. `soft` is the photo once blurred, to read in its place. */
export function lay(
  photo: Uint8ClampedArray<ArrayBuffer>,
  curve: Curve | undefined,
  w: number,
  h: number,
  on = sheet(curve, w, h),
  soft?: Soft,
): Uint8ClampedArray<ArrayBuffer> {
  if (!on) return photo;
  const zoom = bendOf(curve)?.zoom ?? 1;
  const [pw, ph] = needs(curve, w, h);
  const { px, w: sw, h: sh, shrunk } = soft ?? { px: photo, w: pw, h: ph, shrunk: 1 };
  const read = reader(
    on,
    { values: px, w: sw, h: sh, n: 4 },
    {
      midX: pw / 2 / shrunk,
      midY: ph / 2 / shrunk,
      scale: pw / (w * zoom) / shrunk,
      wraps: false,
    },
  );
  const out = new Uint8ClampedArray(w * h * 4);
  const v = [0, 0, 0, 255];
  for (let y = 0, p = 0; y < h; y++) {
    for (let x = 0; x < w; x++, p += 4) {
      read(x, y, v, 3);
      out.set(v, p);
    }
  }
  return out;
}

/** How much a photo's own color goes toward white full in the light, and toward black full in the shade. */
export const PHOTO_LIT = 0.3;
export const PHOTO_SHADE = 0.55;
/** How much of the way to white the brightest of a full Highlight takes it. */
export const PHOTO_GLOW = 0.6;
