/**
 * The wallpaper's wash: the color or gradient laid over a photo by one of the
 * blends, by `amount` of the way from the photo to the blend. A port of
 * Android's `PhotoWash.kt`, which explains each choice. Pixels are Display P3,
 * four bytes each, in the screen's shape already.
 */
import {
  clamp,
  colorAt,
  darker,
  decode,
  fit,
  middle,
  mix,
  Noise,
  type Oklch,
  pickColor,
  ramp,
  type Spec,
  STEPS,
  sags,
  table,
  vivid,
} from './color';

/** Each blend by the key a wallpaper is kept with, and the strength it starts at. The keys are older than the labels: `tint` is Fade, and `color` is Tint. The shader numbers them in this order. */
export const BLENDS = {
  none: { label: 'None', amount: 0 },
  tint: { label: 'Fade', amount: 0.5 },
  duotone: { label: 'Recolor', amount: 1 },
  multiply: { label: 'Darken', amount: 1 },
  screen: { label: 'Lighten', amount: 1 },
  'photo-soft-light': { label: 'Soft', amount: 1 },
  overlay: { label: 'Bold', amount: 1 },
  color: { label: 'Tint', amount: 1 },
  'soft-light': { label: 'Soft overlay', amount: 1 },
} as const;

export type Blend = keyof typeof BLENDS;
export const isBlend = (key: string): key is Blend => Object.hasOwn(BLENDS, key);
/** The blends offered, in the menu's order. None and Soft overlay are read and not offered. */
export const OFFERED: readonly Blend[] = [
  'duotone',
  'multiply',
  'screen',
  'photo-soft-light',
  'overlay',
  'color',
  'tint',
];

export const SATURATION_MAX = 2;
/** The most of its own blur a texture can have. */
export const BLUR_MAX = 2;

/** `amount` from 0, the photo, to 1, the blend whole, and the `saturation` of the result, 1 as it is. `blur` is how much of its own blur a texture over the photo has, 1 where it is missing. */
export interface Wash {
  blend: Blend;
  amount: number;
  saturation: number;
  blur?: number;
}

export const isBare = ({ blend, amount, saturation }: Wash): boolean =>
  (blend === 'none' || amount <= 0) && saturation === 1;

/** Duotone's darkest and lightest, for a color with no chosen second. */
const SHADOW_L = 0.14;
const HIGHLIGHT_L = 0.97;
/** The share of the photo's darkest and lightest pixels Duotone leaves out when it stretches its lightness. */
const CLIP = 0.01;

type Stop = [at: number, color: Oklch];

/** Duotone's ramp from the photo's darkest to its lightest: from the bottom color of a chosen pair to the top one, whichever is darker, through their middle color as far from each as on the gradient, or a monotone of one color. */
function tones(spec: Spec): Stop[] {
  const first = fit(spec.first);
  if (spec.gradient && spec.second) {
    const second = fit(spec.second);
    const mid = middle(spec);
    return mid
      ? [
          [0, second],
          // The bias is from the top color, and this ramp is from the bottom one.
          [1 - spec.bias, fit(mid)],
          [1, first],
        ]
      : [
          [0, second],
          [1, first],
        ];
  }
  return [
    [0, darker(first, Math.max(first.l - SHADOW_L, 0))],
    [clamp((first.l - SHADOW_L) / (HIGHLIGHT_L - SHADOW_L), 0.02, 0.98), first],
    [1, pickColor({ l: HIGHLIGHT_L, vivid: vivid(first) * 0.5, h: first.h })],
  ];
}

function along(stops: Stop[], t: number): Oklch {
  if (t <= stops[0][0]) return stops[0][1];
  for (let i = 1; i < stops.length; i++) {
    const [at, color] = stops[i];
    const [before, from] = stops[i - 1];
    if (t <= at) return mix(from, color, at > before ? (t - before) / (at - before) : 1);
  }
  return stops[stops.length - 1][1];
}

const LINEAR = Float32Array.from({ length: 256 }, (_, i) => decode(i / 255));
export const LUMA = [0.2289746, 0.6917385, 0.0792869] as const;
const luma = (r: number, g: number, b: number) => LUMA[0] * r + LUMA[1] * g + LUMA[2] * b;
const lightness = (px: ArrayLike<number>, p: number) =>
  Math.cbrt(luma(LINEAR[px[p]], LINEAR[px[p + 1]], LINEAR[px[p + 2]]));

/** Lightness levels and places down the gradient in Color's table. */
export const LEVELS = 64;
export const PLACES = 256;

/** What a blend looks up: Duotone's tones; for Color, the gradient's hue and vividness at each place and lightness; for the rest the gradient. */
export function lookup(spec: Spec, blend: Blend, places = PLACES): Float32Array<ArrayBuffer> {
  if (blend === 'duotone') {
    const stops = tones(spec);
    return table(STEPS, (t) => along(stops, t));
  }
  if (blend !== 'color') return ramp(spec);
  const out = new Float32Array(places * (LEVELS + 1) * 3);
  for (let place = 0; place < places; place++) {
    const g = colorAt(spec, place / (places - 1));
    const share = vivid(g);
    out.set(
      table(LEVELS, (l) => pickColor({ l, vivid: share, h: g.h })),
      place * (LEVELS + 1) * 3,
    );
  }
  return out;
}

/** The lightness Duotone stretches from, and how far to: the photo's own, less `CLIP` at each end. */
export function stretch(photo: ArrayLike<number>): { low: number; span: number } {
  const counts = new Uint32Array(256);
  for (let p = 0; p < photo.length; p += 4)
    counts[clamp(Math.round(lightness(photo, p) * 255), 0, 255)]++;
  const cut = Math.trunc((photo.length / 4) * CLIP);
  let lo = 0;
  for (let sum = 0; lo < 255 && sum + counts[lo] <= cut; lo++) sum += counts[lo];
  let hi = 255;
  for (let sum = 0; hi > 0 && sum + counts[hi] <= cut; hi--) sum += counts[hi];
  return hi > lo ? { low: lo / 255, span: (hi - lo) / 255 } : { low: 0, span: 1 };
}

/** `photo` washed as `spec.wash` says; the photo as it is without one. `seed` fixes the noise. */
export function applyWash(
  photo: Uint8ClampedArray<ArrayBuffer>,
  w: number,
  h: number,
  spec: Spec,
  seed = 1,
): Uint8ClampedArray<ArrayBuffer> {
  const { wash } = spec;
  if (!wash || isBare(wash)) return photo;
  const { blend } = wash;
  const amount = blend === 'none' ? 0 : clamp(wash.amount);
  const saturation = clamp(wash.saturation, 0, SATURATION_MAX);
  const colors = lookup(spec, blend);
  const { low, span } = blend === 'duotone' ? stretch(photo) : { low: 0, span: 1 };
  const sag = sags(w);
  const noise = new Noise(seed);
  const out = new Uint8ClampedArray(photo.length);
  const v = [0, 0, 0];
  let p = 0;
  for (let y = 0; y < h; y++) {
    const fromBottom = h - (y + 0.5);
    for (let x = 0; x < w; x++) {
      const t = clamp(1 - (fromBottom - sag[x]) / h);
      let at = 0;
      let f = 0;
      if (blend === 'color') {
        const l = lightness(photo, p) * LEVELS;
        const i = Math.min(l | 0, LEVELS - 1);
        at = (Math.round(t * (PLACES - 1)) * (LEVELS + 1) + i) * 3;
        f = l - i;
      } else {
        const s = (blend === 'duotone' ? clamp((lightness(photo, p) - low) / span) : t) * STEPS;
        const i = Math.min(s | 0, STEPS - 1);
        at = i * 3;
        f = s - i;
      }
      for (let k = 0; k < 3; k++) {
        const b = photo[p + k] / 255;
        const g = colors[at + k] + (colors[at + 3 + k] - colors[at + k]) * f;
        v[k] = b + (separable(blend, b, g) - b) * amount;
      }
      const gray = saturation === 1 ? 0 : luma(v[0], v[1], v[2]);
      for (let k = 0; k < 3; k++) {
        out[p + k] = noise.dither((gray + (v[k] - gray) * saturation) * 255);
      }
      out[p + 3] = 255;
      p += 4;
    }
  }
  return out;
}

/** A separable blend of the photo's channel `b` and the color's `s`, as CSS Compositing defines it. */
function separable(blend: Blend, b: number, s: number): number {
  switch (blend) {
    case 'none':
      return b;
    case 'multiply':
      return b * s;
    case 'screen':
      return b + s - b * s;
    case 'overlay':
      return b <= 0.5 ? 2 * b * s : 1 - 2 * (1 - b) * (1 - s);
    case 'soft-light':
      return softLight(b, s);
    case 'photo-soft-light':
      return softLight(s, b);
    default:
      return s;
  }
}

/** CSS Compositing's soft light of source `s` over backdrop `b`. */
function softLight(b: number, s: number): number {
  if (s <= 0.5) return b - (1 - 2 * s) * b * (1 - b);
  const d = b <= 0.25 ? ((16 * b - 12) * b + 4) * b : Math.sqrt(b);
  return b + (2 * s - 1) * (d - b);
}
