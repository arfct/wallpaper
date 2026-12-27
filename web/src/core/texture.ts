/**
 * The wallpaper's texture: a surface, such as damask or plaster, that the
 * gradient itself lights. A port of Android's `WallpaperTexture.kt`, which
 * explains the light and each choice. `surface.ts` draws each surface.
 */
import { clamp, colorAt, fromLab, lab, type Oklch, type Spec, type Triple, table } from './color';
import { drawTile } from './surface';

/** Each surface by the key a wallpaper is kept with: its tile's size in points, and the fall that leans as far as 0.7 of the most a normal can, and how far down the tile the screen's middle is: Damask's is the middle of a figure. */
export const KINDS = {
  damask: { across: 190, down: 285, slope: 1, middle: 0.75 },
  linen: { across: 125, down: 125, slope: 1, middle: 0.5 },
  herringbone: { across: 80, down: 80, slope: 0.75, middle: 0.5 },
  reeded: { across: 72, down: 24, slope: 1.05, middle: 0.5 },
  seeded: { across: 240, down: 240, slope: 0.8, middle: 0.5 },
  plaster: { across: 300, down: 300, slope: 0.24, middle: 0.5 },
  hammered: { across: 300, down: 300, slope: 0.95, middle: 0.5 },
  mosaic: { across: 256, down: 256, slope: 1, middle: 0.5 },
} as const;

export type Kind = keyof typeof KINDS;
export const KIND_KEYS = Object.keys(KINDS) as Kind[];
export const isKind = (key: string): key is Kind => Object.hasOwn(KINDS, key);

export const SIZE_MIN = 0.5;
export const SIZE_MAX = 2;

/** `kind` at `depth`, from 0 (flat) to 1, and `size`, its tile's scale. */
export interface Texture {
  kind: Kind;
  depth: number;
  size: number;
}

/** For each pixel, in threes, the normal's lean across and down and how much the surface itself catches the light, each -1 to 1. */
export interface Tile {
  w: number;
  h: number;
  values: Float32Array<ArrayBuffer>;
}

/** The width of `texture`'s tile at `unit` pixels a point: whole, so it repeats with no seam. */
export const tileWidth = ({ kind, size }: Texture, unit: number): number =>
  Math.max(Math.round(KINDS[kind].across * clamp(size, SIZE_MIN, SIZE_MAX) * unit), 1);

/** The pixel of `kind`'s tile, `tw` by `th`, at the top left of a picture `w` by `h`: it puts the tile's middle at the picture's, so a change of size grows the texture from there. */
export function start(kind: Kind, tw: number, th: number, w: number, h: number): [number, number] {
  const whole = (v: number, n: number) => ((Math.floor(v) % n) + n) % n;
  return [whole((tw - w) / 2, tw), whole(th * KINDS[kind].middle - h / 2, th)];
}

let last: { kind: Kind; tile: Tile } | undefined;

/** `kind`'s tile, `w` pixels wide. The last one is kept, since a change of color asks for it again. */
export function tile(kind: Kind, w: number): Tile {
  if (last?.kind !== kind || last.tile.w !== w) last = { kind, tile: drawTile(kind, w) };
  return last.tile;
}

/** Steps down the gradient in a `Light`'s tables. */
export const LIGHT_STEPS = 256;
export const SIDE = -0.5;
export const RAKE = 0.35;
const PULL = 0.35;

/** The light a gradient gives, and the colors a slope turns to by its place down that gradient. */
export interface Light {
  /** 0 at the gradient's top and 1 at its bottom; a light at an end stands past it. */
  place: number;
  lit: Float32Array<ArrayBuffer>;
  shade: Float32Array<ArrayBuffer>;
}

export function light(spec: Spec): Light {
  const colors = Array.from({ length: LIGHT_STEPS + 1 }, (_, i) => colorAt(spec, i / LIGHT_STEPS));
  let high = 0;
  let low = 0;
  colors.forEach((c, i) => {
    if (c.l > colors[high].l + 1e-4) high = i;
    if (c.l < colors[low].l - 1e-4) low = i;
  });
  const t = high / LIGHT_STEPS;
  let place = t;
  if (t < 0.25) place = -RAKE + ((0.25 + RAKE) * t) / 0.25;
  else if (t > 0.75) place = 1 + RAKE - ((0.25 + RAKE) * (1 - t)) / 0.25;
  const at = (u: number) => colors[Math.round(u * LIGHT_STEPS)];
  return {
    place,
    lit: table(LIGHT_STEPS, (u) => {
      const c = toward(at(u), colors[high]);
      return { ...c, l: c.l + Math.min(0.18, Math.max(0.99 - c.l, 0) * 0.75) };
    }),
    shade: table(LIGHT_STEPS, (u) => {
      const c = toward(at(u), colors[low]);
      return { ...c, l: c.l - Math.min(0.16, c.l * 0.5) };
    }),
  };
}

/** `PULL` of the way from `a` to `b`, straight across OKLab. */
function toward(a: Oklch, b: Oklch): Oklch {
  const to = lab(b);
  return fromLab(lab(a).map((v, k) => v + (to[k] - v) * PULL) as Triple);
}

/** Turns the gradient's color `v`, 0 to 255, by how `texture` faces the light at a pixel `t` of the way down. */
export function painter(spec: Spec, texture: Texture, w: number, h: number, unit: number) {
  const { w: tw, h: th, values } = tile(texture.kind, tileWidth(texture, unit));
  const [sx, sy] = start(texture.kind, tw, th, w, h);
  const { place, lit, shade } = light(spec);
  const depth = clamp(texture.depth);
  const leans = Float64Array.from({ length: w }, (_, x) => (w / 2 - (x + 0.5)) / (2 * w));
  return (v: Triple, x: number, y: number, t: number): void => {
    const n = (((y + sy) % th) * tw + ((x + sx) % tw)) * 3;
    const ux = leans[x];
    const q = clamp((t - place) / RAKE, -1, 1);
    const lean = values[n] * (ux * q + SIDE) - values[n + 1] * Math.sqrt(1 - ux * ux) * q;
    const face = clamp((lean + values[n + 2]) * depth, -1, 1);
    const to = face < 0 ? shade : lit;
    const share = Math.abs(face);
    const s = t * LIGHT_STEPS;
    const i = Math.min(s | 0, LIGHT_STEPS - 1);
    const f = s - i;
    for (let k = 0; k < 3; k++) {
      const from = to[i * 3 + k];
      v[k] += ((from + (to[i * 3 + 3 + k] - from) * f) * 255 - v[k]) * share;
    }
  };
}
