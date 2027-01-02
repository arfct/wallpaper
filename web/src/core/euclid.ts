/**
 * Euclid's ramps (arfct/quantum, `palette/euclid-palette.json`) for any color:
 * the piece of a ramp an automatic gradient draws. A port of that part of
 * Android's `Euclid.kt`, which explains the numbers.
 */
import {
  BEND_EASE,
  clamp,
  fit,
  linearP3,
  maxChroma,
  type Oklch,
  PIVOT_L,
  shadeBend,
  turn,
} from './color';

/** The lightness of the gray at each step, from the 50 to the 950. */
const LADDER = [
  0.982, 0.9543, 0.926, 0.8971, 0.8673, 0.8368, 0.8053, 0.7728, 0.7393, 0.7045, 0.6683, 0.6305,
  0.5909, 0.549, 0.5044, 0.4566, 0.4044, 0.3486, 0.2631,
];
const LAST = LADDER.length - 1;

/** Hue, light, dark, shade: rose, red, orange, amber, yellow, chartreuse, lime, green, emerald, teal, cyan, sky, blue, cobalt, indigo, iris, violet, purple, fuchsia and pink. */
const FAMILIES: [number, number, number, number][] = [
  [16.44, 0.842, 0.933, 1],
  [29.53, 0.829 * 0.9593, 0.883 * 0.9593, 1],
  [47.6, 0.904, 0.956, 1],
  [77.81, 0.962 * 0.8838, 0.976 * 0.8838, 1.3],
  [98.32, 0.98, 0.96, 1],
  [120, 0.942, 1.135, 1],
  [130.85, 0.889, 0.931, 1],
  [143.58, 0.71, 0.78, 1.3],
  [162.48, 0.707, 0.836, 1.3],
  [182.5, 0.753, 0.822, 1.3],
  [210.22, 0.92, 0.832, 1.3],
  [233.02, 0.979 * 0.8475, 0.869 * 0.8475, 1],
  [246, 1.009, 0.916, 1],
  [259.82, 0.997, 0.851, 1],
  [268, 1.002, 0.896, 1],
  [281.02, 1.009, 0.922, 1],
  [292.72, 0.994, 0.985, 1],
  [303.9, 1.015, 0.991, 1],
  [322.15, 0.976, 0.961, 1],
  [354.31, 0.734, 0.898, 1],
];

function family(hue: number): { light: number; dark: number; shade: number } {
  const next = FAMILIES.find((f) => f[0] > hue) ?? FAMILIES[0];
  const prev = FAMILIES.findLast((f) => f[0] <= hue) ?? FAMILIES[FAMILIES.length - 1];
  const u = turn(hue - prev[0]) / turn(next[0] - prev[0]);
  const [light, dark, shade] = [1, 2, 3].map((k) => prev[k] + (next[k] - prev[k]) * u);
  return { light, dark, shade };
}

/** How far a gray of lightness `l` is down from the 500, 1 at the 950 and 0 from the 500 up. */
const shadeOf = (l: number) => clamp((PIVOT_L - l) / (PIVOT_L - LADDER[LAST]));

/** Tints keep the 500's hue. */
const bend = (hue: number, l: number) => shadeBend(hue) * shadeOf(l) ** BEND_EASE;

/** The hue at its 500 of the ramp that has hue `h` at a gray of lightness `l`: `bend` undone. */
function unbend(h: number, l: number): number {
  let low = h - 40;
  let high = h + 40;
  for (let i = 0; i < 40; i++) {
    const mid = (low + high) / 2;
    if (mid + bend(mid, l) < h) low = mid;
    else high = mid;
  }
  return turn((low + high) / 2);
}

function bell(l: number): number {
  const below = LADDER.findIndex((step) => step <= l);
  let i = LAST;
  if (below === 0) i = 0;
  else if (below > 0) i = below - (l - LADDER[below]) / (LADDER[below - 1] - LADDER[below]);
  const t = i / LAST;
  return 0.8264 + 0.6673 * t - 0.6412 * t * t;
}

const cap = (l: number) => 0.915 * Math.max(1 - l, 0) ** 0.871;

function luminance(color: Oklch): number {
  const [r, g, b] = linearP3(color);
  return 0.2289745641 * r + 0.6917385218 * g + 0.0792869141 * b;
}

/** How far `around` reaches each way, in the lightness of the gray as luminous. */
const REACH = 0.15;
const SIDE = 16;

/** The last ramp made, since a picture asks for it at each step down the gradient. */
let last: { l: number; c: number; h: number; ramp: Oklch[] } | undefined;

/** The piece of a ramp that `color` is the middle of, lightest first. */
export function around(color: Oklch): Oklch[] {
  const { l, c, h } = color;
  if (last?.l !== l || last.c !== c || last.h !== h) last = { l, c, h, ramp: make(color) };
  return last.ramp;
}

function make(color: Oklch): Oklch[] {
  const middle = fit(color);
  const gray = Math.cbrt(clamp(luminance(middle)));
  const hue = unbend(middle.h, gray);
  const { light, dark, shade } = family(hue);
  const chroma = (g: number, l: number, h: number) => {
    const s = shadeOf(g);
    const share = bell(g) * (light + (dark - light) * s) * (1 + (shade - 1) * s);
    return Math.min(share * maxChroma(l, h), cap(l));
  };
  const own = chroma(gray, middle.l, middle.h);
  const scale = own > 1e-6 ? middle.c / own : 0;
  const at = (g: number): Oklch => {
    const h = turn(hue + bend(hue, g));
    const made = (l: number) => ({ l, c: Math.min(scale * chroma(g, l, h), maxChroma(l, h)), h });
    const target = g * g * g;
    let low = 0;
    let high = 1;
    for (let i = 0; i < 24; i++) {
      const mid = (low + high) / 2;
      if (luminance(made(mid)) < target) low = mid;
      else high = mid;
    }
    return made((low + high) / 2);
  };
  const lightest = Math.min(gray + REACH, 1);
  const darkest = Math.max(gray - REACH, 0);
  return Array.from({ length: 2 * SIDE + 1 }, (_, i) => {
    const u = i / SIDE;
    if (i === SIDE) return middle;
    return i < SIDE ? at(lightest + (gray - lightest) * u) : at(gray + (darkest - gray) * (u - 1));
  });
}
