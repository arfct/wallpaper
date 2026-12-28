/** The sizes a picture is offered at. */
export interface Screen {
  name: string;
  w: number;
  h: number;
  /** The radius of the display's corners, as a share of its shorter side. */
  corner: number;
}

/**
 * This device's display in pixels, as it is now: the window can move to another
 * display, and a tablet can turn. A phone's is upright however it is held.
 */
export function here(): Screen {
  // A page zoomed in Chrome counts its zoom here: the picture is larger or smaller, in the same shape.
  let [w, h] = [screen.width, screen.height].map((v) => Math.round(v * devicePixelRatio));
  // iPhones and iPads give the upright size when they are on their side.
  const apple = navigator.vendor.startsWith('Apple');
  if (apple && Math.abs(window.orientation) === 90 && w < h) [w, h] = [h, w];
  const touched = matchMedia('(pointer: coarse)').matches;
  if (touched && w > h * 1.6) [w, h] = [h, w];
  // A page can't ask for its corners.
  const phone = Math.max(w, h) > Math.min(w, h) * 1.6;
  return { name: 'This screen', w, h, corner: !touched ? 0.015 : phone ? 0.14 : 0.03 };
}

export const screens = (): Screen[] => [
  here(),
  { name: 'iPhone', w: 1206, h: 2622, corner: 0.154 },
  { name: 'Android phone', w: 1080, h: 2400, corner: 0.1 },
  { name: 'iPad', w: 2064, h: 2752, corner: 0.03 },
  { name: 'Laptop', w: 2880, h: 1800, corner: 0.015 },
  { name: '4K', w: 3840, h: 2160, corner: 0 },
  { name: '5K', w: 5120, h: 2880, corner: 0 },
];
