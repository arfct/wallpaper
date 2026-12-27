/**
 * The sheet the wallpaper is on, bent into part of a cylinder and seen from
 * straight in front. Its texture or photo bends with it: the pattern closes up
 * toward the edges of a bulge and opens toward a hollow's, and lines along the
 * bend bow. The gradient is the light on it, and stays on the screen.
 */
import { clamp } from './color';

/** Bent `vertical`ly, from its top to its bottom, or `horizontal`ly, from side to side. `amount` is -1, hollow, to 1, bulging. */
export interface Curve {
  axis: 'vertical' | 'horizontal';
  amount: number;
}

/** How far the sheet turns away at the screen's edge at the most, in radians: 50 degrees. */
const MOST = (50 * Math.PI) / 180;
/** How far away it is seen from, in halves of the screen along the bend. */
export const FAR = 3;

/** A curve's cylinder, in halves of the screen along the bend. */
export interface Bend {
  vertical: boolean;
  /** 1 for a bulge, -1 for a hollow. */
  way: number;
  radius: number;
  /** The most of the sheet that shows, in halves of the screen: a photo is scaled by it to reach the edges. */
  zoom: number;
}

export function bendOf(curve?: Curve): Bend | undefined {
  if (!curve || Math.abs(curve.amount) < 0.005) return undefined;
  const way = Math.sign(curve.amount);
  const turn = Math.abs(clamp(curve.amount, -1, 1)) * MOST;
  const deep = 1 - Math.cos(turn);
  // The radius that puts that turn at the screen's edge.
  const radius = 1 / (Math.sin(turn) - (way * deep) / FAR);
  const zoom = Math.max(radius * turn, 1 + (way * radius * deep) / FAR, 1);
  return { vertical: curve.axis === 'vertical', way, radius, zoom };
}

/** Where a line of the screen `p` along the bend, -1 to 1, meets the sheet: how far along the sheet that is, how much wider the sheet's own lines are there, and its lean. */
export function meets({ way, radius }: Bend, p: number): [number, number, number] {
  const a = (way * p) / FAR;
  const turn = Math.asin((p / radius + a) / Math.sqrt(1 + a * a)) - Math.atan(a);
  return [radius * turn, 1 + (way * radius * (1 - Math.cos(turn))) / FAR, way * Math.sin(turn)];
}

/** For each pixel of a picture `w` by `h`, its place on the sheet, in pixels from the middle, and for each line along the bend its lean. */
export function sheet(curve: Curve | undefined, w: number, h: number) {
  const bend = bendOf(curve);
  if (!bend) return undefined;
  const n = bend.vertical ? h : w;
  const place = new Float64Array(n);
  const wide = new Float64Array(n);
  const lean = new Float64Array(n);
  /** How many pixels of the sheet one of the screen's holds, along the bend. */
  const step = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    const [s, m, l] = meets(bend, (2 * (i + 0.5)) / n - 1);
    place[i] = (s * n) / 2;
    wide[i] = m;
    lean[i] = l;
    step[i] = (meets(bend, (2 * (i + 1)) / n - 1)[0] - meets(bend, (2 * i) / n - 1)[0]) * (n / 2);
  }
  return { ...bend, place, wide, lean, step };
}
export type Sheet = NonNullable<ReturnType<typeof sheet>>;

/**
 * Reads a picture `pw` by `ph` with `n` numbers a pixel at a screen's pixel on
 * `on`: the mean over the part of the sheet that pixel holds. `midX` and `midY`
 * are the picture's place at the sheet's middle, and `scale` its pixels to the
 * sheet's. It wraps, or holds its edges.
 */
export function reader(
  on: Sheet,
  screen: { w: number; h: number },
  picture: { values: ArrayLike<number>; w: number; h: number; n: number },
  at: { midX: number; midY: number; scale: number; wraps: boolean },
) {
  const { values, w: pw, h: ph, n } = picture;
  const { midX, midY, scale, wraps } = at;
  const inside = (i: number, size: number) =>
    wraps ? ((i % size) + size) % size : clamp(i, 0, size - 1);
  return (x: number, y: number, out: { [k: number]: number }, count: number) => {
    const i = on.vertical ? y : x;
    const across = (on.vertical ? x + 0.5 - screen.w / 2 : y + 0.5 - screen.h / 2) * on.wide[i];
    const taps = Math.max(Math.ceil(on.step[i] * scale), 1);
    for (let k = 0; k < count; k++) out[k] = 0;
    for (let tap = 0; tap < taps; tap++) {
      const along = on.place[i] + ((tap + 0.5) / taps - 0.5) * on.step[i];
      const px = midX + (on.vertical ? across : along) * scale - 0.5;
      const py = midY + (on.vertical ? along : across) * scale - 0.5;
      const x0 = Math.floor(px);
      const y0 = Math.floor(py);
      const fx = px - x0;
      const fy = py - y0;
      const [l, r] = [inside(x0, pw), inside(x0 + 1, pw)];
      const [t, b] = [inside(y0, ph) * pw, inside(y0 + 1, ph) * pw];
      for (let k = 0; k < count; k++) {
        const top = values[(t + l) * n + k] * (1 - fx) + values[(t + r) * n + k] * fx;
        const bottom = values[(b + l) * n + k] * (1 - fx) + values[(b + r) * n + k] * fx;
        out[k] += (top * (1 - fy) + bottom * fy) / taps;
      }
    }
  };
}

/** The pixels a photo is needed at, to show `curve` in a picture `w` by `h`. */
export function needs(curve: Curve | undefined, w: number, h: number): [number, number] {
  const zoom = bendOf(curve)?.zoom ?? 1;
  return [Math.ceil(w * zoom), Math.ceil(h * zoom)];
}

/** A photo at the size it `needs`, laid on the sheet. */
export function lay(
  photo: Uint8ClampedArray<ArrayBuffer>,
  curve: Curve | undefined,
  w: number,
  h: number,
): Uint8ClampedArray<ArrayBuffer> {
  const on = sheet(curve, w, h);
  if (!on) return photo;
  const [pw, ph] = needs(curve, w, h);
  const read = reader(
    on,
    { w, h },
    { values: photo, w: pw, h: ph, n: 4 },
    { midX: pw / 2, midY: ph / 2, scale: 1, wraps: false },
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
