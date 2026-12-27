/** The sizes a picture is offered at. */
export interface Screen {
  name: string;
  w: number;
  h: number;
}

/** This device's display in pixels. A long phone's is upright however it is held. */
function here(): Screen {
  const touch = matchMedia('(pointer: coarse)').matches;
  // A page zoomed in Chrome counts its zoom here: the picture is larger or smaller, in the same shape.
  let [w, h] = [screen.width, screen.height].map((v) => Math.round(v * devicePixelRatio));
  if (touch && w > h * 1.6) [w, h] = [h, w];
  return { name: 'This screen', w, h };
}

export const screens = (): Screen[] => [
  here(),
  { name: 'iPhone', w: 1206, h: 2622 },
  { name: 'Android phone', w: 1080, h: 2400 },
  { name: 'iPad', w: 2064, h: 2752 },
  { name: 'Laptop', w: 2880, h: 1800 },
  { name: '4K', w: 3840, h: 2160 },
  { name: '5K', w: 5120, h: 2880 },
];
