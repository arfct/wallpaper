/**
 * The wallpaper's texture: a surface, such as damask or plaster, that the
 * gradient itself lights. A port of Android's `WallpaperTexture.kt`, which
 * explains the light and each choice. `surface.ts` draws each surface.
 */
import {
  clamp,
  colorAt,
  fromLab,
  lab,
  type Oklch,
  ramp,
  type Spec,
  STEPS,
  sags,
  type Triple,
  table,
} from './color';
import { PHOTO_LIT, PHOTO_SHADE, reader, sheet } from './curve';
import { drawTile } from './surface';

/** Each surface by the key a wallpaper is kept with: its tile's size in points, and the fall that leans as far as 0.7 of the most a normal can, and how far down the tile the screen's middle is: Damask's is the middle of a figure. `shine` is the Lightbox it starts with. */
export const KINDS = {
  damask: { across: 190, down: 285, slope: 1, middle: 0.75, shine: 0.2 },
  linen: { across: 125, down: 125, slope: 1, middle: 0.5, shine: 0 },
  herringbone: { across: 80, down: 80, slope: 0.75, middle: 0.5, shine: 0.1 },
  reeded: { across: 72, down: 24, slope: 1.05, middle: 0.5, shine: 0.8 },
  seeded: { across: 240, down: 240, slope: 0.8, middle: 0.5, shine: 0.4 },
  plaster: { across: 300, down: 300, slope: 0.24, middle: 0.5, shine: 0 },
  hammered: { across: 300, down: 300, slope: 0.95, middle: 0.5, shine: 0.9 },
  mosaic: { across: 256, down: 256, slope: 1, middle: 0.5, shine: 0.4 },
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

/** How far down the gradient a slope all the way over reflects from. */
export const WRAP = 0.45;
/** How soft a lightbox's edge is on a texture's own slopes, and on the sheet's slow bend, where a short one would show as a stripe. */
export const SOFT = [0.12, 0.6] as const;
/** How much of a slope's place is within `from` to `to`, its edges `soft`. The far edge moves out as they soften. */
const band = (v: number, from: number, to: number, soft: number) => {
  const step = (e: number) => {
    const s = clamp((v - e) / soft + 0.5);
    return s * s * (3 - 2 * s);
  };
  return step(from) * (1 - step(to + soft - SOFT[0]));
};
/** The lightboxes a slope reflects: a wide one where the light is, `q` above or below, and a tall one at the left. `bent` is how much of the slope is the sheet's bend. */
const boxes = (nx: number, ny: number, q: number, bent: number) => {
  const soft = SOFT[0] + (SOFT[1] - SOFT[0]) * bent;
  return Math.min(
    band(ny * -Math.sign(q), 0.28, 0.62, soft) * band(Math.abs(nx), -1, 0.5, soft) * Math.abs(q) +
      band(-nx, 0.36, 0.62, soft) * band(Math.abs(ny), -1, 0.5, soft) * 0.6,
    1,
  );
};

/** A slope without its slight waviness, which would ripple the edge of a panel the whole sheet reflects, and show where the tile repeats. */
const settled = (nx: number, ny: number) => {
  const s = clamp((Math.sqrt(nx * nx + ny * ny) - SETTLE[0]) / (SETTLE[1] - SETTLE[0]));
  return s * s * (3 - 2 * s);
};
/** The leans between which a slope goes from none to all of itself in the lightboxes. */
export const SETTLE = [0.04, 0.2] as const;

const FLAT: Tile = { w: 1, h: 1, values: new Float32Array(3) };

/** Turns the gradient's color `v`, 0 to 255, by how `spec`'s texture and curve face the light at a pixel `t` of the way down. */
export function painter(spec: Spec, w: number, h: number, unit: number) {
  const { texture } = spec;
  const { w: tw, h: th, values } = texture ? tile(texture.kind, tileWidth(texture, unit)) : FLAT;
  const [sx, sy] = texture ? start(texture.kind, tw, th, w, h) : [0, 0];
  const { place, lit, shade } = light(spec);
  const depth = clamp(texture?.depth ?? 0);
  const on = sheet(spec.curve, w, h);
  // Flat, the tile lies on whole pixels and is read as it is.
  const read =
    on &&
    texture &&
    reader(
      on,
      { w, h },
      { values, w: tw, h: th, n: 3 },
      { midX: sx + w / 2, midY: sy + h / 2, scale: 1, wraps: true },
    );
  const m = [0, 0, 0];
  const reflect = clamp(spec.reflect ?? 0);
  const colors = ramp(spec);
  const leans = Float64Array.from({ length: w }, (_, x) => (w / 2 - (x + 0.5)) / (2 * w));
  return (v: Triple, x: number, y: number, t: number): void => {
    if (read) read(x, y, m, 3);
    else {
      const n = (((y + sy) % th) * tw + ((x + sx) % tw)) * 3;
      for (let k = 0; k < 3; k++) m[k] = values[n + k];
    }
    const ux = leans[x];
    const q = clamp((t - place) / RAKE, -1, 1);
    const mx = m[0] * depth;
    const my = m[1] * depth;
    const bentX = on && !on.vertical ? on.lean[x] : 0;
    const bentY = on?.vertical ? on.lean[y] : 0;
    const nx = mx + bentX;
    const ny = my + bentY;
    const lean = nx * (ux * q + SIDE) - ny * Math.sqrt(1 - ux * ux) * q;
    const face = clamp(lean + m[2] * depth, -1, 1);
    if (reflect > 0) {
      t = clamp(t + reflect * WRAP * ny);
      const s = t * STEPS;
      const i = Math.min(s | 0, STEPS - 1);
      for (let k = 0; k < 3; k++) {
        const from = colors[i * 3 + k];
        v[k] = (from + (colors[i * 3 + 3 + k] - from) * (s - i)) * 255;
      }
    }
    const to = face < 0 ? shade : lit;
    const share = Math.abs(face);
    const s = t * LIGHT_STEPS;
    const i = Math.min(s | 0, LIGHT_STEPS - 1);
    const f = s - i;
    for (let k = 0; k < 3; k++) {
      const from = to[i * 3 + k];
      v[k] += ((from + (to[i * 3 + 3 + k] - from) * f) * 255 - v[k]) * share;
    }
    if (reflect > 0) {
      const own = settled(mx, my);
      const sheetLean = Math.abs(bentX + bentY);
      const share = sheetLean / (sheetLean + own * Math.hypot(mx, my) + 1e-6);
      const box = boxes(mx * own + bentX, my * own + bentY, q, share) * reflect * 0.9;
      for (let k = 0; k < 3; k++) {
        const from = lit[i * 3 + k];
        v[k] += ((from + (lit[i * 3 + 3 + k] - from) * f) * 255 - v[k]) * box;
      }
    }
  };
}

/** Lights a photo already on the sheet as its curve faces the gradient's light, in the photo's own colors. */
export function shine(px: Uint8ClampedArray, spec: Spec, w: number, h: number) {
  const on = sheet(spec.curve, w, h);
  if (!on) return;
  const { place } = light(spec);
  const sag = sags(w);
  for (let y = 0, p = 0; y < h; y++) {
    for (let x = 0; x < w; x++, p += 4) {
      const t = clamp(1 - (h - (y + 0.5) - sag[x]) / h);
      const ux = (w / 2 - (x + 0.5)) / (2 * w);
      const q = clamp((t - place) / RAKE, -1, 1);
      const face = on.vertical
        ? -on.lean[y] * Math.sqrt(1 - ux * ux) * q
        : on.lean[x] * (ux * q + SIDE);
      for (let k = 0; k < 3; k++) {
        const v = px[p + k];
        px[p + k] = face > 0 ? v + (255 - v) * PHOTO_LIT * face : v * (1 + PHOTO_SHADE * face);
      }
    }
  }
}
