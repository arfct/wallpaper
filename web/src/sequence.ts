/**
 * The wallpapers the opening page goes through: a palette of Sanzo Wada's, plain or
 * with a texture, and each turned slowly into the next, which changes its colors, its
 * texture or both. The page's words are straight on them, so only colors that they
 * can be read on are used.
 */
import { clamp, colorAt, linearP3, mix, type Oklch, type Spec } from './core/color';
import { PALETTES } from './core/palettes';
import { KIND_KEYS, type Texture } from './core/texture';

const DEPTH = 0.6;
/** The least contrast between the words and the colors behind them. A texture's light takes some of it. */
export const CONTRAST = 6;
/** Where the words are down the picture, from a phone's first line on. */
const WORDS = [0.55, 0.7, 0.85, 1];

export type Ink = 'black' | 'white';

/** The better of black and white on the lowest color of `spec`, which the words are nearest and their shadow is made of, and its least contrast behind them. */
export function ink(spec: Spec): { ink: Ink; contrast: number } {
  const lights = WORDS.map((t) => {
    const [r, g, b] = linearP3(colorAt(spec, t));
    return 0.229 * r + 0.6917 * g + 0.0793 * b;
  });
  const white = (light: number) => 1.05 / (light + 0.05);
  const black = (light: number) => (light + 0.05) / 0.05;
  const lowest = lights[lights.length - 1];
  return white(lowest) > black(lowest)
    ? { ink: 'white', contrast: white(Math.max(...lights)) }
    : { ink: 'black', contrast: black(Math.min(...lights)) };
}

/** `colors` from top to bottom. All have a middle color, so that any two can be mixed. */
function gradient(colors: Oklch[]): Spec {
  const spec: Spec = {
    first: colors[0],
    second: colors[colors.length - 1],
    gradient: true,
    bias: 0.5,
  };
  return { ...spec, mid: colors.length === 3 ? colors[1] : colorAt(spec, 0.5) };
}

/** The palettes that can be read on, each either way up. */
export const GRADIENTS: Spec[] = PALETTES.flatMap((colors) => [colors, colors.toReversed()])
  .map(gradient)
  .filter((spec) => ink(spec).contrast >= CONTRAST);

const TEXTURES: (Texture | undefined)[] = [
  undefined,
  ...KIND_KEYS.map((kind) => ({ kind, depth: DEPTH, size: 1 })),
];

/** One of `from`, by `chance` from 0 up to 1. */
const one = <T>(from: T[], chance: number): T => from[Math.floor(chance * from.length)];

/** What comes after `now`: other colors, another texture, or both. Without one, any. */
export function next(now?: Spec, random: () => number = Math.random): Spec {
  const what = now ? one(['colors', 'texture', 'both'], random()) : 'both';
  const colors = now && what === 'texture' ? now : one(GRADIENTS, random());
  if (now && what === 'colors') return { ...colors, texture: now.texture };
  const others = TEXTURES.filter((texture) => !now || texture?.kind !== now.texture?.kind);
  return { ...colors, texture: one(others, random()) };
}

const smooth = (t: number) => t * t * (3 - 2 * t);

/** One texture sinks into the colors before another rises. It lies flat between, for as long as its tile may take to draw. */
function risen(a: Texture | undefined, b: Texture | undefined, t: number): Texture | undefined {
  if (a && b && a.kind === b.kind) {
    return { ...b, depth: a.depth + (b.depth - a.depth) * smooth(t) };
  }
  if (a && t < 0.35) return { ...a, depth: a.depth * (1 - smooth(t / 0.35)) };
  if (b) return { ...b, depth: b.depth * smooth(clamp((t - 0.6) / 0.4)) };
  return undefined;
}

/** `t` of the way from `a`, any wallpaper, to `b`, one of this sequence's. Each color goes round the hues, since straight across is through gray. */
export function turned(a: Spec, b: Spec, t: number): Spec {
  if (t >= 1) return b;
  const k = smooth(clamp(t));
  const mid = (spec: Spec) => spec.mid ?? colorAt(spec, 0.5);
  return {
    ...b,
    first: mix(colorAt(a, 0), b.first, k),
    mid: mix(mid(a), mid(b), k),
    second: mix(colorAt(a, 1), b.second ?? b.first, k),
    texture: risen(a.texture, b.texture, clamp(t)),
  };
}

/** `spec` as the editor takes it: a texture too faint to see is left out. */
export function caught(spec: Spec): Spec {
  const { texture } = spec;
  if (!texture) return spec;
  const depth = Math.round(texture.depth * 100) / 100;
  return { ...spec, texture: depth < 0.05 ? undefined : { ...texture, depth } };
}
