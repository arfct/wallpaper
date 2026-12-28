/**
 * The color wheel: a ring of hues around a disc of one hue's lightness and
 * chroma. The disc is white at the top, black at the bottom, gray down its left
 * edge, and the hue at its purest in P3 at the middle of its right edge. It is
 * shown turned, so that its purest color is beside the hue on the ring.
 */
import {
  clamp,
  cusp,
  encode,
  linearP3,
  maxChroma,
  type Oklch,
  type Pick,
  toe,
  toeInverse,
  turn,
} from './color';

/** A point of the disc: across to the right and up, from its center, 1 at its edge. */
export interface Place {
  x: number;
  y: number;
}

/** How much of the disc's height is all white at the top, and all black at the bottom. */
const CAP = 0.05;

/** `place`, or the nearest point of the disc's edge when it is outside. */
export function within({ x, y }: Place): Place {
  const far = Math.max(Math.hypot(x, y), 1);
  return { x: x / far, y: y / far };
}

/** Half the disc's width at a height. */
const reach = (y: number) => Math.sqrt(Math.max(1 - y * y, 0));

/** How much the purest colors linger near the hue's peak, so it glows there without a crease across the disc. */
const GLOW = 0.8;

/** `up` with its way from the middle bent by `power`: 0, 0.5 and 1 stay. */
const linger = (up: number, power: number): number =>
  0.5 + 0.5 * Math.sign(up - 0.5) * Math.abs(2 * up - 1) ** power;

/**
 * The lightness `up` the disc, 0 to 1, for a share of the most chroma. The grays
 * run evenly from black to white. The purest colors pass the hue's own lightness,
 * `peak`, halfway up, and the colors between are mixed from the two. All of it is
 * in lightness as the eye steps it, Ottosson's `toe`.
 */
function lightness(at: number, vivid: number, peak: number): number {
  const up = linger(at, 1 + GLOW * vivid);
  const edge = up < 0.5 ? 2 * up * peak : peak + (2 * up - 1) * (1 - peak);
  return toeInverse(up + (edge - up) * vivid);
}

/** The other way: how far up the disc a lightness is. */
function height(l: number, vivid: number, peak: number): number {
  const middle = 0.5 + (peak - 0.5) * vivid;
  const light = toe(l);
  const up =
    light < middle
      ? (0.5 * light) / middle
      : 0.5 + (0.5 * (light - middle)) / Math.max(1 - middle, 1e-9);
  return linger(up, 1 / (1 + GLOW * vivid));
}

function shares({ x, y }: Place): { up: number; vivid: number } {
  const half = reach(y);
  return {
    up: clamp(((y + 1) / 2 - CAP) / (1 - 2 * CAP)),
    vivid: half > 1e-6 ? clamp((x / half + 1) / 2) : 0,
  };
}

/** The color at a point of the disc for hue `h`. */
export function at(place: Place, h: number): Pick {
  const { up, vivid } = shares(within(place));
  return { l: clamp(lightness(up, vivid, toe(cusp(h).l))), vivid, h };
}

/** Where a color is on the disc for its hue. White is at the very top, and black at the bottom. */
export function placeOf({ l, vivid, h }: Pick): Place {
  if (l < 1e-4) return { x: 0, y: -1 };
  if (l > 1 - 1e-4) return { x: 0, y: 1 };
  const up = clamp(height(l, vivid, toe(cusp(h).l)));
  const y = 2 * (CAP + up * (1 - 2 * CAP)) - 1;
  return { x: (2 * vivid - 1) * reach(y), y };
}

/** Steps of lightness the disc's most chroma is worked out at; it is drawn on every change of hue. */
const LEVELS = 256;

/** The disc for hue `h` as P3 pixels, in a square `size` across. Its corners are filled, for a round clip to cut. */
export function disc(h: number, size: number): Uint8ClampedArray<ArrayBuffer> {
  const out = new Uint8ClampedArray(size * size * 4);
  const peak = toe(cusp(h).l);
  const most = Float64Array.from({ length: LEVELS + 2 }, (_, i) =>
    maxChroma(Math.min(i / LEVELS, 1), h),
  );
  const color: Oklch = { l: 0, c: 0, h };
  let p = 0;
  for (let row = 0; row < size; row++) {
    const y = 1 - (2 * (row + 0.5)) / size;
    for (let column = 0; column < size; column++) {
      const { up, vivid } = shares({ x: (2 * (column + 0.5)) / size - 1, y });
      color.l = clamp(lightness(up, vivid, peak));
      const level = color.l * LEVELS;
      const i = Math.floor(level);
      color.c = vivid * (most[i] + (most[i + 1] - most[i]) * (level - i));
      for (const v of linearP3(color)) out[p++] = Math.round(encode(clamp(v)) * 255);
      out[p++] = 255;
    }
  }
  return out;
}

/** A point of the wheel as shown, on the disc before it was turned to hue `h`. */
export function unturned({ x, y }: Place, h: number): Place {
  const angle = (h / 180) * Math.PI;
  const [cos, sin] = [Math.cos(angle), Math.sin(angle)];
  return { x: x * cos - y * sin, y: x * sin + y * cos };
}

/** The hue at a point of the ring: 0 at the right, and round clockwise. */
export const hueAt = ({ x, y }: Place): number => turn((Math.atan2(-y, x) * 180) / Math.PI);
