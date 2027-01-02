/**
 * What part of a photo shows: the place on it at the middle of the picture, 0 to 1
 * across and down, how many times larger it is than it need be to cover, and how far
 * it is turned. `PhotoPlace` in both kits is a port, and `test/place.json` holds the
 * three together.
 */
import { clamp } from './color';

export interface PhotoPlace {
  x: number;
  y: number;
  zoom: number;
  /** In degrees clockwise, over -180 to 180. */
  turn: number;
}

/** A width and a height. */
export type Size = [w: number, h: number];

export const ZOOM_MIN = 1;
export const ZOOM_MAX = 3;
/** How near upright or a quarter turn a pinch is held there, in degrees. */
const LEVEL = 4;
export const WHOLE: PhotoPlace = { x: 0.5, y: 0.5, zoom: 1, turn: 0 };

/** `turn` within half a turn either way. */
export function around(turn: number): number {
  const on = ((turn % 360) + 360) % 360;
  return on > 180 ? on - 360 : on;
}

/** The cosine and sine of a turn, exact at quarter turns. */
export function bearing(turn: number): [cos: number, sin: number] {
  const quarter = { 0: [1, 0], 90: [0, 1], 180: [-1, 0], [-90]: [0, -1] }[around(turn)];
  if (quarter) return quarter as [number, number];
  const angle = (turn * Math.PI) / 180;
  return [Math.cos(angle), Math.sin(angle)];
}

/** `x` and `y` on the picture as they lie along the photo's own sides. */
function along([x, y]: Size, turn: number): Size {
  const [cos, sin] = bearing(turn);
  return [cos * x + sin * y, cos * y - sin * x];
}

/** How much of the turned photo `canvas` takes, along the photo's own sides. */
function taken([w, h]: Size, turn: number): Size {
  const [cos, sin] = bearing(turn).map(Math.abs);
  return [cos * w + sin * h, sin * w + cos * h];
}

/** How much larger than itself a photo of `image` is drawn at to cover `canvas`. */
export function scaled({ zoom, turn }: PhotoPlace, [w, h]: Size, canvas: Size): number {
  const [across, down] = taken(canvas, turn);
  return Math.max(across / w, down / h) * zoom;
}

/** The size a photo of `image` is drawn at to cover `canvas`, before it is turned. */
export function drawn(place: PhotoPlace, image: Size, canvas: Size): Size {
  const scale = scaled(place, image, canvas);
  return [image[0] * scale, image[1] * scale];
}

/** The nearest place to `place` at which the photo covers `canvas`. */
export function fitted(place: PhotoPlace, image: Size, canvas: Size): PhotoPlace {
  const zoom = clamp(place.zoom, ZOOM_MIN, ZOOM_MAX);
  const turn = around(place.turn);
  const [w, h] = drawn({ ...place, zoom, turn }, image, canvas);
  const [tw, th] = taken(canvas, turn);
  const across = Math.min(tw / w, 1) / 2;
  const down = Math.min(th / h, 1) / 2;
  return { x: clamp(place.x, across, 1 - across), y: clamp(place.y, down, 1 - down), zoom, turn };
}

/** `start` moved by a drag of `dx` and `dy` across `canvas`. */
export function moved(start: PhotoPlace, dx: number, dy: number, image: Size, canvas: Size) {
  const [w, h] = drawn(start, image, canvas);
  const [x, y] = along([dx, dy], start.turn);
  return fitted({ ...start, x: start.x - x / w, y: start.y - y / h }, image, canvas);
}

/** `start` made `times` as large and turned `by` degrees, with what is `at` from the middle of `canvas` kept there. It is no smaller than covers, so a turn can make it larger. */
export function pinched(
  start: PhotoPlace,
  times: number,
  by: number,
  at: Size,
  image: Size,
  canvas: Size,
): PhotoPlace {
  const turn = by ? level(start.turn + by) : start.turn;
  const next = { ...start, turn, zoom: 1 };
  const size = scaled(start, image, canvas) * times;
  next.zoom = clamp(size / scaled(next, image, canvas), ZOOM_MIN, ZOOM_MAX);
  const was = drawn(start, image, canvas);
  const now = drawn(next, image, canvas);
  const [from, to] = [along(at, start.turn), along(at, turn)];
  next.x += from[0] / was[0] - to[0] / now[0];
  next.y += from[1] / was[1] - to[1] / now[1];
  return fitted(next, image, canvas);
}

/** `turn`, or the quarter turn it is near. */
function level(turn: number): number {
  const quarter = Math.round(turn / 90) * 90;
  return around(Math.abs(turn - quarter) <= LEVEL ? quarter : turn);
}
