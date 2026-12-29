/**
 * What part of a photo shows: the place on it at the middle of the picture, 0 to 1
 * across and down, and how many times larger it is than it need be to cover. After
 * the Apple apps' `WallpaperPicture.Place`.
 */
import { clamp } from './color';

export interface PhotoPlace {
  x: number;
  y: number;
  zoom: number;
}

/** A width and a height. */
export type Size = [w: number, h: number];

export const ZOOM_MIN = 1;
export const ZOOM_MAX = 3;
export const WHOLE: PhotoPlace = { x: 0.5, y: 0.5, zoom: 1 };

/** The size a photo of `image` is drawn at to cover `canvas`. */
export function drawn({ zoom }: PhotoPlace, [w, h]: Size, [cw, ch]: Size): Size {
  const scale = Math.max(cw / w, ch / h) * zoom;
  return [w * scale, h * scale];
}

/** The nearest place to `place` at which the photo covers `canvas`. */
export function fitted(place: PhotoPlace, image: Size, canvas: Size): PhotoPlace {
  const zoom = clamp(place.zoom, ZOOM_MIN, ZOOM_MAX);
  const [w, h] = drawn({ ...place, zoom }, image, canvas);
  const across = Math.min(canvas[0] / w, 1) / 2;
  const down = Math.min(canvas[1] / h, 1) / 2;
  return { x: clamp(place.x, across, 1 - across), y: clamp(place.y, down, 1 - down), zoom };
}

/** `start` moved by a drag of `dx` and `dy` across `canvas`. */
export function moved(start: PhotoPlace, dx: number, dy: number, image: Size, canvas: Size) {
  const [w, h] = drawn(start, image, canvas);
  return fitted({ ...start, x: start.x - dx / w, y: start.y - dy / h }, image, canvas);
}

/** `start` made `times` as large, with what is `x` and `y` from the middle of `canvas` kept there. */
export function zoomed(
  start: PhotoPlace,
  times: number,
  [x, y]: Size,
  image: Size,
  canvas: Size,
): PhotoPlace {
  const next = { ...start, zoom: clamp(start.zoom * times, ZOOM_MIN, ZOOM_MAX) };
  const was = drawn(start, image, canvas);
  const now = drawn(next, image, canvas);
  next.x += x / was[0] - x / now[0];
  next.y += y / was[1] - y / now[1];
  return fitted(next, image, canvas);
}
