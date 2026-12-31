/**
 * The wallpaper's texture: a surface, such as damask or plaster, that the
 * gradient itself lights. A port of Android's `WallpaperTexture.kt`, which
 * explains the light and each choice. `surface.ts` draws each surface.
 */
import { type Soft, soften } from './blur';
import {
  clamp,
  colorAt,
  fromLab,
  lab,
  type Oklch,
  type Place,
  ramp,
  type Spec,
  STEPS,
  sags,
  type Triple,
  table,
  unitFor,
} from './color';
import {
  bendOf,
  type Curve,
  lay,
  needs,
  PHOTO_GLOW,
  PHOTO_LIT,
  PHOTO_SHADE,
  reader,
  type Sheet,
  type Spot,
  sheet,
  shows,
} from './curve';
import { isSheet } from './scatter';
import { drawTile } from './surface';

/** Each surface by the key a wallpaper is kept with: its tile's size in points, and the fall that leans as far as 0.7 of the most a normal can, and how far down the tile the screen's middle is: Damask's is the middle of a figure. `shine` is the Lightbox it starts with, and `bends` how far in points a slope all the way over moves the photo seen through it. `blurs` is how far in points it scatters that photo: plaster soaks it up, and clear glass hardly does. */
export const KINDS = {
  damask: {
    across: 190,
    down: 285,
    slope: 1,
    middle: 0.75,
    shine: 0.2,
    bends: 14,
    blurs: 1.5,
  },
  linen: { across: 125, down: 125, slope: 1, middle: 0.5, shine: 0, bends: 6, blurs: 1.2 },
  herringbone: {
    across: 80,
    down: 80,
    slope: 0.75,
    middle: 0.5,
    shine: 0.1,
    bends: 7,
    blurs: 1.6,
  },
  reeded: {
    across: 72,
    down: 24,
    slope: 1.05,
    middle: 0.5,
    shine: 0.8,
    bends: 16,
    blurs: 1.8,
  },
  seeded: { across: 240, down: 240, slope: 0.8, middle: 0.5, shine: 0.4, bends: 30, blurs: 1 },
  plaster: { across: 300, down: 300, slope: 0.24, middle: 0.5, shine: 0, bends: 22, blurs: 5 },
  hammered: {
    across: 300,
    down: 300,
    slope: 0.95,
    middle: 0.5,
    shine: 0.9,
    bends: 28,
    blurs: 3,
  },
  mosaic: {
    across: 256,
    down: 256,
    slope: 1,
    middle: 0.5,
    shine: 0.4,
    bends: 0,
    blurs: 1.6,
  },
} as const;

/** Mosaic's squares and the lines between are this many points, and the square's middle is this much of the way across. Each shows one color of the photo. */
export const SQUARE = { across: 4, middle: 0.375 } as const;

/** Reeded bends the photo by its slope and not its lean, so the most at a rib's edges, where the glass is steep. This is the least of `1 - lean²` it is divided by the root of. */
export const STEEP = 0.04;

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

/** What to draw of a texture: `w` by `h` pixels at `scale` pixels a point. */
export interface Shape {
  kind: Kind;
  w: number;
  h: number;
  scale: number;
}

/** For each pixel, in threes, the normal's lean across and down and how much the surface itself catches the light, each -1 to 1. */
export interface Tile {
  w: number;
  h: number;
  values: Float32Array<ArrayBuffer>;
}

/** The pixels a point `texture` is drawn at, where the picture has `unit`. */
const scaleOf = ({ size }: Texture, unit: number) => clamp(size, SIZE_MIN, SIZE_MAX) * unit;

/** What a picture `w` by `h` at `unit` pixels a point needs of `texture`: a tile a whole number of pixels each way, so it repeats with no seam, or for one that never repeats as much as shows of it on `curve`. */
export function shapeOf(
  texture: Texture,
  curve: Curve | undefined,
  w: number,
  h: number,
  unit: number,
): Shape {
  const { kind } = texture;
  const scale = scaleOf(texture, unit);
  if (isSheet(kind)) {
    const seen = shows(curve, w, h);
    // As much more at each side, so its middle is the picture's, and two pixels to read between.
    const [aw, ah] = [w, h].map((n, k) => n + 2 * (Math.ceil((seen[k] - n) / 2) + 2));
    return { kind, w: aw, h: ah, scale };
  }
  const { across, down } = KINDS[kind];
  const tw = Math.max(Math.round(across * scale), 1);
  return { kind, w: tw, h: Math.max(Math.round((tw * down) / across), 1), scale };
}

/** The pixel of `kind`'s tile, `tw` by `th`, at the top left of a picture `w` by `h`: it puts the tile's middle at the picture's, so a change of size grows the texture from there. */
export function start(kind: Kind, tw: number, th: number, w: number, h: number): [number, number] {
  const whole = (v: number, n: number) => ((Math.floor(v) % n) + n) % n;
  return [whole((tw - w) / 2, tw), whole(th * KINDS[kind].middle - h / 2, th)];
}

let last: { key: string; tile: Tile } | undefined;

/** What tells one `Shape` from another. A tile's size is its scale. */
export const keyOf = ({ kind, w, h, scale }: Shape): string =>
  `${kind} ${w} ${h} ${isSheet(kind) ? scale : ''}`;

/** The tile `shape` asks for. The last one is kept, since a change of color asks for it again. */
export function tile(shape: Shape): Tile {
  const key = keyOf(shape);
  if (last?.key !== key) last = { key, tile: drawTile(shape) };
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

/** The gradient's colors at each step, and which are its lightest and darkest. */
function ends(spec: Spec) {
  const colors = Array.from({ length: LIGHT_STEPS + 1 }, (_, i) => colorAt(spec, i / LIGHT_STEPS));
  let high = 0;
  let low = 0;
  colors.forEach((c, i) => {
    if (c.l > colors[high].l + 1e-4) high = i;
    if (c.l < colors[low].l - 1e-4) low = i;
  });
  return { colors, high, low };
}

/** How far down the gradient it is lightest, 0 to 1. */
export const lightest = (spec: Spec): number => ends(spec).high / LIGHT_STEPS;

export function light(spec: Spec): Light {
  const { colors, high, low } = ends(spec);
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
/** The lightboxes' glows on the sphere a slope reflects: the lean at each one's middle, and how far it reaches along and across. */
export const GLOW = { middle: 0.6, along: 0.6, across: 0.75, side: 0.6 } as const;
/** A glow `along` and `across` from its middle, 1 there and fading smoothly to 0 where it ends. */
const glow = (along: number, across: number) => {
  const a = (along - GLOW.middle) / GLOW.along;
  const b = across / GLOW.across;
  const near = Math.max(1 - a * a - b * b, 0);
  return near * near;
};
/** The light a slope reflects from the two: one where the light is, `q` above or below, and a dimmer one at the left. */
const boxes = (nx: number, ny: number, q: number) =>
  1 - (1 - glow(ny * -Math.sign(q), nx) * Math.abs(q)) * (1 - glow(-nx, ny) * GLOW.side);

/** Where the light is until it is moved: at the left, as far down as the gradient is lightest. */
export const lampAt = (spec: Spec): Place => [0.12, clamp(lightest(spec), 0.08, 0.92)];

/** How a light put over the sheet falls: `over` is how far over it is, in pictures' heights, `tight` how small its glow, and `dims` how much a full Highlight darkens the sheet `reach` from it. */
export const LAMP = { over: 0.5, tight: 14, dims: 0.55, reach: 0.8 } as const;

/** A light put at `at` on a picture `w` by `h`, for a Highlight of `reflect`. */
function lampOver([x, y]: Place, w: number, h: number, reflect: number) {
  // A weak Highlight still shows where it is.
  const strength = Math.sqrt(reflect);
  const { over, tight, dims, reach } = LAMP;
  let ax = 0;
  let ay = 0;
  return {
    /** Sets the pixel the others are asked about. */
    from(px: number, py: number) {
      ax = (px + 0.5 - x * w) / h;
      ay = (py + 0.5 - y * h) / h;
    },
    /** How a slope there faces it, from -1 to 1. */
    face(nx: number, ny: number, sheen: number) {
      const far = Math.min(Math.sqrt(ax * ax + ay * ay) / reach, 1);
      const dim = dims * strength * far * far * (3 - 2 * far);
      return clamp(
        sheen - nx * clamp(ax / RAKE, -1, 1) - ny * clamp(ay / RAKE, -1, 1) - dim,
        -1,
        1,
      );
    },
    /** How much of it a slope there reflects straight out of the screen. */
    glow(nx: number, ny: number) {
      const far = Math.sqrt(ax * ax + ay * ay + over * over);
      const [hx, hy, hz] = [-ax / far, -ay / far, over / far + 1];
      const up = Math.sqrt(Math.max(1 - nx * nx - ny * ny, 0));
      const facing = (nx * hx + ny * hy + up * hz) / Math.sqrt(hx * hx + hy * hy + hz * hz);
      return Math.max(facing, 0) ** tight * strength;
    },
  };
}

/** A slope without its slight waviness, which would ripple the edge of a panel the whole sheet reflects, and show where the tile repeats. */
const settled = (nx: number, ny: number) => {
  const s = clamp((Math.sqrt(nx * nx + ny * ny) - SETTLE[0]) / (SETTLE[1] - SETTLE[0]));
  return s * s * (3 - 2 * s);
};
/** The leans between which a slope goes from none to all of itself in the lightboxes. */
export const SETTLE = [0.04, 0.2] as const;

const FLAT: Tile = { w: 1, h: 1, values: new Float32Array(3) };

/** A slope as it faces a viewer: the texture's lean on the sheet, what catches the light by itself, and the sheet's own lean. */
type Slope = [x: number, y: number, sheen: number, bentX: number, bentY: number];

/** What finds the `Slope` of `spec`'s texture and curve at a pixel. */
function slopes(spec: Spec, w: number, h: number, unit: number) {
  const { texture } = spec;
  const { w: tw, h: th, values } = texture ? tile(shapeOf(texture, spec.curve, w, h, unit)) : FLAT;
  const [sx, sy] = texture ? start(texture.kind, tw, th, w, h) : [0, 0];
  const depth = clamp(texture?.depth ?? 0);
  const on = sheet(spec.curve, w, h);
  // Flat, the tile lies on whole pixels and is read as it is.
  const read =
    on &&
    texture &&
    reader(
      on,
      { values, w: tw, h: th, n: 3 },
      { midX: sx + w / 2, midY: sy + h / 2, scale: 1, wraps: true },
    );
  const m = [0, 0, 0];
  const spot: Spot = [0, 0, 0, 0];
  return (x: number, y: number, out: Slope): void => {
    if (read) read(x, y, m, 3);
    else {
      const n = (((y + sy) % th) * tw + ((x + sx) % tw)) * 3;
      for (let k = 0; k < 3; k++) m[k] = values[n + k];
    }
    on?.(x + 0.5, y + 0.5, spot);
    const [, , bentX, bentY] = spot;
    // A slope is foreshortened where the sheet turns away.
    const away =
      (depth * (m[0] * bentX + m[1] * bentY)) /
      (1 + Math.sqrt(Math.max(1 - bentX * bentX - bentY * bentY, 0)));
    out[0] = m[0] * depth - bentX * away;
    out[1] = m[1] * depth - bentY * away;
    out[2] = m[2] * depth;
    out[3] = bentX;
    out[4] = bentY;
  };
}

/** Turns the gradient's color `v`, 0 to 255, by how `spec`'s texture and curve face the light at a pixel `t` of the way down. */
export function painter(spec: Spec, w: number, h: number, unit: number) {
  const { place, lit, shade } = light(spec);
  const slope = slopes(spec, w, h, unit);
  const at: Slope = [0, 0, 0, 0, 0];
  const reflect = clamp(spec.reflect ?? 0);
  const lamp = spec.light && lampOver(spec.light, w, h, reflect);
  const colors = ramp(spec);
  const leans = Float64Array.from({ length: w }, (_, x) => (w / 2 - (x + 0.5)) / (2 * w));
  return (v: Triple, x: number, y: number, t: number): void => {
    const ux = leans[x];
    const q = clamp((t - place) / RAKE, -1, 1);
    slope(x, y, at);
    const [mx, my, sheen, bentX, bentY] = at;
    const nx = mx + bentX;
    const ny = my + bentY;
    const lean = nx * (ux * q + SIDE) - ny * Math.sqrt(1 - ux * ux) * q;
    lamp?.from(x, y);
    const face = lamp ? lamp.face(nx, ny, sheen) : clamp(lean + sheen, -1, 1);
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
      const [sx, sy] = [mx * own + bentX, my * own + bentY];
      const box = (lamp ? lamp.glow(sx, sy) : boxes(sx, sy, q) * reflect) * 0.9;
      for (let k = 0; k < 3; k++) {
        const from = lit[i * 3 + k];
        v[k] += ((from + (lit[i * 3 + 3 + k] - from) * f) * 255 - v[k]) * box;
      }
    }
  };
}

/**
 * `photo`, at the size it `needs`, laid on the sheet and seen through the texture as
 * through a pane of glass whose back is flat: a slope shows what is behind its higher
 * side, so a bump makes it larger. Past its edges the photo turns back. The texture
 * scatters it too, by `blurs`, and Mosaic lays it in squares of one color each.
 */
export function behind(
  photo: Uint8ClampedArray<ArrayBuffer>,
  spec: Spec,
  w: number,
  h: number,
  unit = unitFor(w, h),
): Uint8ClampedArray<ArrayBuffer> {
  const { texture, curve, wash } = spec;
  if (!texture?.depth) return lay(photo, curve, w, h);
  const { w: tw, h: th, values } = tile(shapeOf(texture, curve, w, h, unit));
  const [sx, sy] = start(texture.kind, tw, th, w, h);
  const depth = clamp(texture.depth);
  const far = depth * bendsBy(texture, unit);
  const square = squareOf(texture, unit);
  const steep = texture.kind === 'reeded';
  const soft = softened(photo, texture, curve, w, h, wash?.blur, unit);
  const on = sheet(curve, w, h);
  const through: Sheet = (x, y, out) => {
    if (on) on(x, y, out);
    else {
      out[0] = x - w / 2;
      out[1] = y - h / 2;
    }
    if (square) {
      for (let k = 0; k < 2; k++) {
        // The squares are counted from the picture's middle pixel.
        const n = k ? h : w;
        const at = n / 2 - Math.floor(n / 2) + out[k];
        out[k] += ((Math.floor(at / square) + SQUARE.middle) * square - at) * depth;
      }
      return;
    }
    const px = sx + w / 2 + out[0] - 0.5;
    const py = sy + h / 2 + out[1] - 0.5;
    const x0 = Math.floor(px);
    const y0 = Math.floor(py);
    const fx = px - x0;
    const fy = py - y0;
    const l = ((x0 % tw) + tw) % tw;
    const r = l + 1 === tw ? 0 : l + 1;
    const t = ((y0 % th) + th) % th;
    const d = (t + 1 === th ? 0 : t + 1) * tw;
    for (let k = 0; k < 2; k++) {
      const top = values[(t * tw + l) * 3 + k] * (1 - fx) + values[(t * tw + r) * 3 + k] * fx;
      const bottom = values[(d + l) * 3 + k] * (1 - fx) + values[(d + r) * 3 + k] * fx;
      const lean = top * (1 - fy) + bottom * fy;
      out[k] -= (steep ? lean / Math.sqrt(Math.max(1 - lean * lean, STEEP)) : lean) * far;
    }
  };
  return lay(photo, curve, w, h, through, soft);
}

/** How many pixels Mosaic's squares are apart, or 0 for another texture. */
export const squareOf = (texture: Texture, unit: number): number =>
  texture.kind === 'mosaic' ? SQUARE.across * scaleOf(texture, unit) : 0;

/** How many pixels a slope all the way over moves the photo behind `texture`: a larger one is thicker. */
export const bendsBy = (texture: Texture, unit: number): number =>
  KINDS[texture.kind].bends * scaleOf(texture, unit);

/** How many pixels `texture` blurs the photo behind it: more the deeper it is, and the larger, and by the wash's `blur`. */
export const blursBy = ({ kind, depth, size }: Texture, unit: number, blur = 1): number =>
  KINDS[kind].blurs * clamp(depth) * clamp(size, SIZE_MIN, SIZE_MAX) * unit * blur;

/** `photo`, at the size `curve` needs, blurred as `texture` does in a picture `w` by `h`, by `blur` of its own. */
export function softened(
  photo: Uint8ClampedArray<ArrayBuffer>,
  texture: Texture,
  curve: Curve | undefined,
  w: number,
  h: number,
  blur = 1,
  unit = unitFor(w, h),
): Soft {
  const [pw, ph] = needs(curve, w, h);
  // The photo's pixels to the picture's.
  const scale = pw / (w * (bendOf(curve)?.zoom ?? 1));
  return soften(photo, pw, ph, blursBy(texture, unit, blur) * scale);
}

/** Lights a photo already on the sheet as its texture and curve face the gradient's light, in the photo's own colors. */
export function shine(
  px: Uint8ClampedArray,
  spec: Spec,
  w: number,
  h: number,
  unit = unitFor(w, h),
) {
  if (!spec.texture && !bendOf(spec.curve)) return;
  const { place } = light(spec);
  const sag = sags(w);
  const slope = slopes(spec, w, h, unit);
  const reflect = clamp(spec.reflect ?? 0);
  const lamp = spec.light && lampOver(spec.light, w, h, reflect);
  const at: Slope = [0, 0, 0, 0, 0];
  for (let y = 0, p = 0; y < h; y++) {
    for (let x = 0; x < w; x++, p += 4) {
      const t = clamp(1 - (h - (y + 0.5) - sag[x]) / h);
      const ux = (w / 2 - (x + 0.5)) / (2 * w);
      const q = clamp((t - place) / RAKE, -1, 1);
      slope(x, y, at);
      const [nx, ny] = [at[0] + at[3], at[1] + at[4]];
      const lean = nx * (ux * q + SIDE) - ny * Math.sqrt(1 - ux * ux) * q;
      lamp?.from(x, y);
      const face = lamp ? lamp.face(nx, ny, at[2]) : clamp(lean + at[2], -1, 1);
      const own = reflect && settled(at[0], at[1]);
      const [sx, sy] = [at[0] * own + at[3], at[1] * own + at[4]];
      const box = reflect && (lamp ? lamp.glow(sx, sy) : boxes(sx, sy, q) * reflect) * PHOTO_GLOW;
      for (let k = 0; k < 3; k++) {
        const v = px[p + k];
        const c = face > 0 ? v + (255 - v) * PHOTO_LIT * face : v * (1 + PHOTO_SHADE * face);
        px[p + k] = c + (255 - c) * box;
      }
    }
  }
}
