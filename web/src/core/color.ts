/**
 * The wallpaper's color: one color, or two as a raking gradient, chosen and
 * mixed in OKLCH and drawn in Display P3.
 *
 * A port of Android's `ColorWallpaper.kt`, which explains each choice, by way
 * of the Swift. `golden.json` holds all three to the same pictures.
 */

import type { Curve } from './curve';
import { around } from './euclid';
import { painter, type Texture } from './texture';
import type { Wash } from './wash';

/** Lightness 0 to 1, chroma 0 to about 0.37, hue in degrees. */
export interface Oklch {
  l: number;
  c: number;
  h: number;
}

export type Triple = [number, number, number];
/** Across and down a picture, 0 to 1. */
export type Place = [x: number, y: number];

/**
 * `first` alone, or a gradient from it at the top to `second` at the bottom.
 * With no `second` the gradient is automatic: the piece of Euclid's ramp that
 * `first` is the middle of. `mid` is passed `bias` of the way down.
 */
export interface Spec {
  first: Oklch;
  gradient: boolean;
  second?: Oklch;
  mid?: Oklch;
  bias: number;
  texture?: Texture;
  curve?: Curve;
  /** How much the surface reflects the gradient as a room around it with two lightboxes, 0 to 1. */
  reflect?: number;
  /** Where the light was put, 0 to 1 across and down the picture; without it the gradient places it. The line leaves it out, since an older app refuses a word it doesn't know. */
  light?: Place;
  wash?: Wash;
}

export const BIAS_MIN = 0.25;
export const BIAS_MAX = 0.75;
/** Steps of the gradient computed in OKLCH; between them it is linear in P3's channels. */
export const STEPS = 1024;
/** The width of each channel's noise, in 8-bit steps. */
export const NOISE = 4;

export const PIVOT_L = 0.7045;
const SHADE_END_L = 0.2631;
export const BEND_EASE = 1.5;
/** Euclid's shading bend (arfct/quantum, `bend.shade`), a Fourier series in hue: a1, b1, a2, b2, … */
const SHADE_BEND = [-5.107, -12.175, 10.051, -0.639, 2.868, 2.957, -1.424, -0.378];

export const clamp = (v: number, low = 0, high = 1): number => Math.min(Math.max(v, low), high);
const radians = (degrees: number) => (degrees / 180) * Math.PI;
const degrees = (rad: number) => (rad * 180) / Math.PI;
/** `h` brought to 0 up to 360. */
export const turn = (h: number): number => ((h % 360) + 360) % 360;

export const isAuto = (spec: Spec): boolean => spec.gradient && !spec.second;
export const middle = (spec: Spec): Oklch | undefined =>
  spec.gradient && spec.second ? spec.mid : undefined;
export const top = (spec: Spec): Oklch => (isAuto(spec) ? around(spec.first)[0] : spec.first);
export const bottom = (spec: Spec): Oklch => {
  if (spec.second) return spec.second;
  const ramp = around(spec.first);
  return ramp[ramp.length - 1];
};

/** Chartreuse, whose hue Euclid holds as it darkens, and its neighbors yellow and lime, by where the bend is whole again. */
const HELD_HUE = 120;
const HELD_FROM = 98.32;
const HELD_TO = 130.85;

/** The degrees Euclid's shading turns a ramp of hue `h` by its 950. */
export function shadeBend(h: number): number {
  const th = radians(h);
  let sum = 0;
  for (let n = 1; n <= SHADE_BEND.length / 2; n++) {
    sum += SHADE_BEND[2 * n - 2] * Math.cos(n * th) + SHADE_BEND[2 * n - 1] * Math.sin(n * th);
  }
  const hue = turn(h);
  const share =
    hue < HELD_HUE
      ? (HELD_HUE - hue) / (HELD_HUE - HELD_FROM)
      : (hue - HELD_HUE) / (HELD_TO - HELD_HUE);
  return sum * Math.min(share, 1);
}

/** A shade of `color`, darker by `by`, its hue bent as Euclid bends a ramp, and as vivid there. */
export function darker(color: Oklch, by: number): Oklch {
  const l = Math.max(color.l - by, 0);
  const position = clamp((color.l - l) / (PIVOT_L - SHADE_END_L));
  return pickColor({
    l,
    vivid: vivid(color),
    h: turn(color.h + shadeBend(color.h) * position ** BEND_EASE),
  });
}

// The picker

/** A color as the picker holds it: lightness, hue, and its share of the most chroma P3 holds there. */
export interface Pick {
  l: number;
  vivid: number;
  h: number;
}

export const pickColor = (p: Pick): Oklch => ({ l: p.l, c: p.vivid * maxChroma(p.l, p.h), h: p.h });

export function vivid(color: Oklch): number {
  const most = maxChroma(color.l, color.h);
  return most > 1e-6 ? clamp(color.c / most) : 0;
}

/** `color` as the picker holds it. A gray has no hue of its own and takes `hue`. */
export function pick(color: Oklch, hue: number): Pick {
  const v = vivid(color);
  return { l: clamp(color.l), vivid: v, h: v < 0.004 ? hue : color.h };
}

/** A lightness, and a chroma P3 holds at every hue there. */
const STRIP_L = 0.76;
const STRIP_C = 0.125;

export interface Hsv {
  s: number;
  v: number;
}

/** The picker's field for a hue, as P3 pixels: saturation across, value from the top down. */
export function field(h: number, columns: number, rows: number): Uint8ClampedArray<ArrayBuffer> {
  const out = new Uint8ClampedArray(columns * rows * 4);
  const at = cusp(h);
  let p = 0;
  for (let y = 0; y < rows; y++) {
    for (let x = 0; x < columns; x++) {
      const c = p3(okhsv(h, x / (columns - 1), 1 - y / (rows - 1), at));
      for (let k = 0; k < 3; k++) out[p++] = Math.round(c[k] * 255);
      out[p++] = 255;
    }
  }
  return out;
}

const HSV_S0 = 0.5;
const TOE_1 = 0.206;
const TOE_2 = 0.03;
const TOE_3 = (1 + TOE_1) / (1 + TOE_2);

/** OKLab's lightness in even steps to the eye, near CIELAB's (Ottosson's `toe`). */
export function toe(x: number): number {
  const a = TOE_3 * x - TOE_1;
  return 0.5 * (a + Math.sqrt(a * a + 4 * TOE_2 * TOE_3 * x));
}

export const toeInverse = (x: number) => (x * x + TOE_1 * x) / (TOE_3 * (x + TOE_2));

function hsvScale(lvt: number, cvt: number, h: number): number {
  const most = Math.max(...linearP3({ l: lvt, c: cvt, h }));
  return most > 1e-9 ? Math.cbrt(1 / most) : 1;
}

type Cusp = { l: number; c: number };

/** Okhsv (Björn Ottosson, 2021) over Display P3. */
export function okhsv(h: number, s: number, v: number, { l: cl, c: cc }: Cusp = cusp(h)): Oklch {
  if (v <= 0) return { l: 0, c: 0, h };
  const sMax = cc / cl;
  const tMax = cc / (1 - cl);
  const k = 1 - HSV_S0 / sMax;
  const d = HSV_S0 + tMax - tMax * k * s;
  const lv = 1 - (s * HSV_S0) / d;
  const cv = (s * tMax * HSV_S0) / d;
  const l = v * lv;
  const lvt = toeInverse(lv);
  const cvt = (cv * lvt) / lv;
  const lt = toeInverse(l);
  const c = (v * cv * lt) / l;
  const scale = hsvScale(lvt, cvt, h);
  return { l: clamp(lt * scale), c: c * scale, h };
}

/** Where `color` is on the field for its hue, or for `hue` when it is a gray. */
export function hsv(color: Oklch, hue: number): Hsv {
  if (color.l <= 1e-9) return { s: 0, v: 0 };
  const h = color.c < 1e-6 ? hue : color.h;
  const { l: cl, c: cc } = cusp(h);
  const sMax = cc / cl;
  const tMax = cc / (1 - cl);
  const k = 1 - HSV_S0 / sMax;
  const t = tMax / (color.c + color.l * tMax);
  const lv = t * color.l;
  const cv = t * color.c;
  const lvt = toeInverse(lv);
  const cvt = (cv * lvt) / lv;
  const l = color.l / hsvScale(lvt, cvt, h);
  return {
    s: clamp(((HSV_S0 + tMax) * cv) / (tMax * HSV_S0 + tMax * k * cv)),
    v: clamp(toe(l) / lv),
  };
}

/** The lightness and chroma of the hue's purest P3 color, by bisection. */
export function cusp(h: number): Cusp {
  const inside = (s: number) => Math.min(...linearP3({ l: 1, c: s, h })) >= 0;
  let low = 0;
  let high = 0.05;
  while (inside(high) && high < 4) {
    low = high;
    high += 0.05;
  }
  for (let i = 0; i < 40; i++) {
    const mid = (low + high) / 2;
    if (inside(mid)) low = mid;
    else high = mid;
  }
  const l = Math.cbrt(1 / Math.max(...linearP3({ l: 1, c: low, h })));
  return { l, c: l * low };
}

/**
 * The colors a strip of hues is drawn in, from hue 0 round to 360: each `vivid` of the way
 * from one lightness and chroma for all of them, 0, to its purest, 1. Close together, since
 * the purest turn sharply at P3's primaries.
 */
export const hues = (vivid: number): Oklch[] =>
  Array.from({ length: 181 }, (_, i) => {
    const h = i * 2;
    const { l, c } = cusp(h);
    return { l: STRIP_L + (l - STRIP_L) * vivid, c: STRIP_C + (c - STRIP_C) * vivid, h };
  });

export const maxChroma = (l: number, h: number): number => fit({ l, c: 0.5, h }).c;

// Color spaces

type Matrix = readonly number[];

const apply = (m: Matrix, x: number, y: number, z: number): Triple => [
  m[0] * x + m[1] * y + m[2] * z,
  m[3] * x + m[4] * y + m[5] * z,
  m[6] * x + m[7] * y + m[8] * z,
];

const times = (a: Matrix, b: Matrix): Matrix =>
  a.map((_, i) => {
    const row = i - (i % 3);
    const col = i % 3;
    return a[row] * b[col] + a[row + 1] * b[3 + col] + a[row + 2] * b[6 + col];
  });

function inverse([a, b, c, d, e, f, g, h, i]: Matrix): Matrix {
  const det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
  return [
    e * i - f * h,
    c * h - b * i,
    b * f - c * e,
    f * g - d * i,
    a * i - c * g,
    c * d - a * f,
    d * h - e * g,
    b * g - a * h,
    a * e - b * d,
  ].map((v) => v / det);
}

const SRGB_TO_XYZ: Matrix = [
  0.4123907993, 0.3575843394, 0.1804807884, 0.2126390059, 0.7151686788, 0.0721923954, 0.0193308187,
  0.1191947798, 0.9505321522,
];
const P3_TO_XYZ: Matrix = [
  0.4865709486, 0.2656676932, 0.1982172852, 0.2289745641, 0.6917385218, 0.0792869141, 0,
  0.0451133819, 1.0439443689,
];
const SRGB_TO_LMS: Matrix = [
  0.4122214708, 0.5363325363, 0.0514459929, 0.2119034982, 0.6806995451, 0.1073969566, 0.0883024619,
  0.2817188376, 0.6299787005,
];
const LMS_TO_LAB: Matrix = [
  0.2104542553, 0.793617785, -0.0040720468, 1.9779984951, -2.428592205, 0.4505937099, 0.0259040371,
  0.7827717662, -0.808675766,
];
const LMS_TO_P3 = inverse(times(times(SRGB_TO_LMS, inverse(SRGB_TO_XYZ)), P3_TO_XYZ));
const LAB_TO_LMS = inverse(LMS_TO_LAB);
/** Linear sRGB to linear P3 and back, row by row. */
export const SRGB_TO_P3 = times(inverse(P3_TO_XYZ), SRGB_TO_XYZ);
export const P3_TO_SRGB = inverse(SRGB_TO_P3);

/** sRGB's curve, which Display P3 shares: a channel 0 to 1 to linear light. */
export const decode = (v: number): number =>
  v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
export const encode = (v: number): number =>
  v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055;

/** Linear Display P3 for `color`, unclamped. */
export function linearP3({ l, c, h }: Oklch): Triple {
  const [x, y, z] = apply(LAB_TO_LMS, l, c * Math.cos(radians(h)), c * Math.sin(radians(h)));
  return apply(LMS_TO_P3, x * x * x, y * y * y, z * z * z);
}

/** `color` as Display P3's three channels, 0 to 1 on its curve, fitted first. */
export function p3(color: Oklch): Triple {
  const [r, g, b] = linearP3(fit(color));
  return [encode(clamp(r)), encode(clamp(g)), encode(clamp(b))];
}

/** `color` for a stylesheet or a canvas. */
export function css(color: Oklch): string {
  const [r, g, b] = p3(color);
  return `color(display-p3 ${r.toFixed(4)} ${g.toFixed(4)} ${b.toFixed(4)})`;
}

/** `#rrggbb` read as sRGB. */
export function parse(hex: string): Oklch | undefined {
  const digits = /^#?([0-9a-f]{6})$/i.exec(hex.trim())?.[1];
  if (!digits) return undefined;
  const [r, g, b] = [0, 2, 4].map((i) => decode(Number.parseInt(digits.slice(i, i + 2), 16) / 255));
  const [x, y, z] = apply(SRGB_TO_LMS, r, g, b).map(Math.cbrt);
  return fromLab(apply(LMS_TO_LAB, x, y, z), 0, 1e-7);
}

export const lab = ({ l, c, h }: Oklch): Triple => [
  l,
  c * Math.cos(radians(h)),
  c * Math.sin(radians(h)),
];

/** OKLab as OKLCH; one with less chroma than `gray` has `hue`. */
export function fromLab([l, a, b]: Triple, hue = 0, gray = 0): Oklch {
  const c = Math.hypot(a, b);
  return { l, c, h: c < gray ? hue : turn(degrees(Math.atan2(b, a))) };
}

function inGamut(color: Oklch): boolean {
  const [r, g, b] = linearP3(color);
  return Math.min(r, g, b) >= -1e-6 && Math.max(r, g, b) <= 1 + 1e-6;
}

/** `color`, with less chroma where P3 cannot show it, at the same lightness and hue. */
export function fit(color: Oklch): Oklch {
  const start = { l: clamp(color.l), c: Math.max(color.c, 0), h: color.h };
  if (inGamut(start)) return start;
  let low = 0;
  let high = start.c;
  for (let i = 0; i < 24; i++) {
    const mid = (low + high) / 2;
    if (inGamut({ l: start.l, c: mid, h: start.h })) low = mid;
    else high = mid;
  }
  return { l: start.l, c: low, h: start.h };
}

/** The color `t` of the way from `a` to `b`, the short way round the hue. A gray takes the other's hue. */
export function mix(a: Oklch, b: Oklch, t: number): Oklch {
  const ha = a.c < 1e-4 ? b.h : a.h;
  const hb = b.c < 1e-4 ? a.h : b.h;
  let dh = (hb - ha) % 360;
  if (dh > 180) dh -= 360;
  else if (dh < -180) dh += 360;
  return { l: a.l + (b.l - a.l) * t, c: a.c + (b.c - a.c) * t, h: turn(ha + dh * t) };
}

/**
 * How far along the color curve the gradient is `t` of the way down, for a
 * middle color `bias` of the way down: monotone, and a straight line at 0.5.
 */
export function ease(t: number, bias: number): number {
  const b = clamp(bias, BIAS_MIN, BIAS_MAX);
  const s1 = 0.5 / b;
  const s2 = 0.5 / (1 - b);
  const m = 2 / (1 / s1 + 1 / s2);
  const [x0, w, y0, m0, m1] = t <= b ? [0, b, 0, s1, m] : [b, 1 - b, 0.5, m, s2];
  const x = clamp((t - x0) / w);
  const x2 = x * x;
  const x3 = x2 * x;
  const start = y0 * (2 * x3 - 3 * x2 + 1) + w * m0 * (x3 - 2 * x2 + x);
  const end = (y0 + 0.5) * (-2 * x3 + 3 * x2) + w * m1 * (x3 - x2);
  return clamp(start + end);
}

/** The gradient's color `t` of the way down, in gamut. */
export function colorAt(spec: Spec, t: number): Oklch {
  if (!spec.gradient) return fit(spec.first);
  if (!spec.second) {
    const ramp = around(spec.first);
    const at = clamp(t) * (ramp.length - 1);
    const i = Math.min(Math.floor(at), ramp.length - 2);
    return fit(mix(ramp[i], ramp[i + 1], at - i));
  }
  const first = fit(spec.first);
  const last = fit(spec.second);
  if (!spec.mid) return mix(first, last, t);
  const mid = fit(spec.mid);
  const u = ease(t, spec.bias);
  const a = lab(first);
  const b = lab(last);
  const m = lab(mid);
  const v = a.map((from, k) => {
    const handle = 2 * m[k] - (from + b[k]) / 2;
    return (1 - u) * (1 - u) * from + 2 * u * (1 - u) * handle + u * u * b[k];
  }) as Triple;
  v[0] = clamp(v[0]);
  return fit(fromLab(v, mid.h, 1e-6));
}

// Drawing

/** `count` + 1 colors from `at` 0 to 1, as P3's channels in threes. */
export function table(count: number, at: (t: number) => Oklch): Float32Array<ArrayBuffer> {
  const out = new Float32Array((count + 1) * 3);
  for (let i = 0; i <= count; i++) out.set(p3(at(i / count)), i * 3);
  return out;
}

export const ramp = (spec: Spec): Float32Array<ArrayBuffer> =>
  table(STEPS, (t) => colorAt(spec, t));

/** How far each column's line of one color sags below the middle's: an arc of a circle twice the picture's width across. */
export function sags(w: number): Float64Array {
  const r = 2 * w;
  return Float64Array.from({ length: w }, (_, x) => {
    const dx = x + 0.5 - w / 2;
    return r - Math.sqrt(Math.max(r * r - dx * dx, 0));
  });
}

/** The pixels to a point of a picture `w` by `h`, as the Mac app takes them for a display and the phone app for a phone. */
export const unitFor = (w: number, h: number): number => (w > h ? h / 720 : w / 412);

/** xorshift64 in two halves: a fresh number for each channel, so the noise is a different color at every pixel. */
export class Noise {
  private high: number;
  private low: number;

  constructor(seed: number) {
    this.high = 0x5;
    this.low = (seed ^ 0xdeece66d) | 0;
  }

  /** `v`, on 0 to 255, with its noise, rounded. */
  dither(v: number): number {
    let { high, low } = this;
    high ^= (high << 13) | (low >>> 19);
    low ^= low << 13;
    low ^= (low >>> 7) | (high << 25);
    high ^= high >>> 7;
    high ^= (high << 17) | (low >>> 15);
    low ^= low << 17;
    this.high = high;
    this.low = low;
    const n = ((high >>> 8) / 16777216 - 0.5) * NOISE;
    return Math.min(Math.max(Math.trunc(v + n + 0.5), 0), 255);
  }
}

/** The picture as Display P3 pixels. `seed` fixes the noise; `unit` is its pixels to a point, which sizes a texture. */
export function render(
  spec: Spec,
  w: number,
  h: number,
  seed = 1,
  unit = unitFor(w, h),
): Uint8ClampedArray<ArrayBuffer> {
  const out = new Uint8ClampedArray(w * h * 4);
  const paint = spec.texture || spec.curve || spec.reflect ? painter(spec, w, h, unit) : undefined;
  if (!spec.gradient && !paint) {
    const [r, g, b] = p3(spec.first).map((v) => Math.round(v * 255));
    // One 32-bit write a pixel, in the order the bytes lie in.
    const pixel = new Uint32Array(new Uint8Array([r, g, b, 255]).buffer)[0];
    new Uint32Array(out.buffer).fill(pixel);
    return out;
  }
  const lut = ramp(spec).map((v) => v * 255);
  const sag = sags(w);
  const noise = new Noise(seed);
  const v: Triple = [0, 0, 0];
  let p = 0;
  for (let y = 0; y < h; y++) {
    const fromBottom = h - (y + 0.5);
    for (let x = 0; x < w; x++) {
      const t = clamp(1 - (fromBottom - sag[x]) / h);
      const s = t * STEPS;
      const i = Math.min(s | 0, STEPS - 1);
      const f = s - i;
      const at = i * 3;
      v[0] = lut[at] + (lut[at + 3] - lut[at]) * f;
      v[1] = lut[at + 1] + (lut[at + 4] - lut[at + 1]) * f;
      v[2] = lut[at + 2] + (lut[at + 5] - lut[at + 2]) * f;
      if (paint) paint(v, x, y, t);
      out[p] = noise.dither(v[0]);
      out[p + 1] = noise.dither(v[1]);
      out[p + 2] = noise.dither(v[2]);
      out[p + 3] = 255;
      p += 4;
    }
  }
  return out;
}
