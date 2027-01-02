/**
 * A wallpaper as the parameters after a link's ?, where the server can read them too. The README lists them. `WallpaperLink` in both
 * kits is a port, and `test/links.json` holds the three to the same links. An older link
 * has them, or the line the apps keep, after its #, and still opens.
 */
import { BIAS_MAX, BIAS_MIN, clamp, type Oklch, parse, type Spec } from './color';
import { AXES } from './curve';
import { read } from './line';
import { around, type PhotoPlace, WHOLE, ZOOM_MAX, ZOOM_MIN } from './place';
import { isKind, SIZE_MAX, SIZE_MIN } from './texture';
import { BLENDS, BLUR_MAX, type Blend, SATURATION_MAX } from './wash';

/** `spec` has a wash where there is an `image`, whose address is all a link has of it. */
export interface Link {
  spec: Spec;
  image?: string;
  place: PhotoPlace;
}

const IMAGE_MAX = 2048;
/** The colors of an image that came without any, for when some are laid over it. */
const PLAIN = [
  { l: 0.8, c: 0.155, h: 62 },
  { l: 0.66, c: 0.235, h: 12 },
  { l: 0.4, c: 0.135, h: 300 },
];
/** What a texture, a bend and a blend are where the link doesn't say. Links leave these out, so they can't change. */
const DEPTH = 0.6;
const BEND = 0.5;

/** The blends by the names the editor shows, since the keys are older than those. */
const NAMES = Object.fromEntries(
  Object.entries(BLENDS).map(([key, { label }]) => [
    label.toLowerCase().replace(' ', '-'),
    key as Blend,
  ]),
);
const nameOf = (blend: Blend) => Object.keys(NAMES).find((name) => NAMES[name] === blend)!;

/** `v` to so many places, without the zeros at its end. */
const short = (v: number, places = 3) => String(Number(v.toFixed(places)));
const escaped = (text: string) =>
  encodeURIComponent(text)
    .replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`)
    .replaceAll('%3A', ':')
    .replaceAll('%2F', '/');

const colorOf = ({ l, c, h }: Oklch) =>
  [short(l, 4), short(c, 4), short(((h % 360) + 360) % 360, 1)].join('-');

/** The parameters, without the ? before them. */
export function writeLink({ spec, image, place }: Link): string {
  const { first, second, mid, bias, texture, curve, reflect, light, wash } = spec;
  const parts: string[] = [];
  const add = (key: string, value: string, usual?: string) => {
    if (value !== usual) parts.push(`${key}=${value}`);
  };
  if (!spec.gradient) add('type', 'solid');
  const colors = !spec.gradient || !second ? [first] : mid ? [first, mid, second] : [first, second];
  add('colors', colors.map(colorOf).join(','));
  if (colors.length === 3) add('middle', short(bias), '0.5');
  if (texture) {
    add('texture', texture.kind);
    add('depth', short(texture.depth), short(DEPTH));
    add('size', short(texture.size), '1');
  }
  if (curve) {
    add('bend', short(curve.amount));
    add('axis', curve.axis, 'vertical');
  }
  if (reflect !== undefined) add('lighting', short(reflect));
  if (light) add('light', light.map((v) => short(v)).join(','));
  if (image) {
    add('image', escaped(image));
    const {
      blend,
      amount,
      saturation,
      blur = 1,
    } = wash ?? { blend: 'none', amount: 0, saturation: 1 };
    add('blend', nameOf(blend), 'recolor');
    add('strength', short(amount), short(BLENDS[blend].amount));
    add('saturation', short(saturation), '1');
    add('blur', short(blur), '1');
    add('position', `${short(place.x)},${short(place.y)}`, '0.5,0.5');
    add('zoom', short(place.zoom), '1');
    add('rotation', short(place.turn, 1), '0');
  }
  return parts.join('&');
}

/** A plain decimal: `Number` takes more, such as nothing at all. */
const number = (text?: string) =>
  text !== undefined && /^-?(\d+\.?\d*|\.\d+)$/.test(text) ? Number(text) : undefined;

/** The numbers in `text`, if there are `count` of them. */
function numbers(text: string | undefined, count: number): number[] | undefined {
  const all = text?.split(',').map(number);
  return all?.length === count && all.every((v) => v !== undefined) ? all : undefined;
}

/** L-C-H, or six hex digits as the web writes sRGB. */
function readColor(text: string): Oklch | undefined {
  if (/^[0-9a-f]{6}$/i.test(text)) return parse(text);
  const [l, c, h, ...more] = text.split('-').map(number);
  if (l === undefined || c === undefined || h === undefined || more.length) return undefined;
  return { l: clamp(l), c: clamp(c, 0, 0.5), h: h % 360 };
}

function readColors(text?: string): Oklch[] | undefined {
  const colors = text?.split(',').map(readColor);
  if (!colors || colors.length > 3 || colors.some((c) => !c)) return undefined;
  return colors as Oklch[];
}

/** An image's address on the web, if `text` is one. */
export function imageAddress(text = ''): string | undefined {
  if (text.length > IMAGE_MAX || !/^https:\/\/[^/?#@\s]+([/?#]\S*)?$/i.test(text)) return undefined;
  return URL.canParse(text) ? text : undefined;
}

function values(query: string): Map<string, string> {
  const all = new Map<string, string>();
  for (const part of query.split('&')) {
    const at = part.indexOf('=');
    const key = part.slice(0, at);
    const value = decoded(part.slice(at + 1));
    if (at > 0 && value && !all.has(key)) all.set(key, value);
  }
  return all;
}

/** What parameters hold; undefined without colors or an image. Any other value that can't be read is as if it weren't there. */
function readValues(query: string): Link | undefined {
  const all = values(query);
  const image = imageAddress(all.get('image'));
  const given = readColors(all.get('colors'));
  if (!given && !image) return undefined;
  const amount = (key: string, usual: number, low = 0, high = 1) =>
    clamp(number(all.get(key)) ?? usual, low, high);

  const colors = given ?? PLAIN;
  const gradient = all.get('type') !== 'solid';
  const spec: Spec = { first: colors[0], gradient, bias: 0.5 };
  if (gradient && colors.length > 1) spec.second = colors[colors.length - 1];
  if (gradient && colors.length === 3) {
    spec.mid = colors[1];
    spec.bias = amount('middle', 0.5, BIAS_MIN, BIAS_MAX);
  }
  const kind = all.get('texture') ?? '';
  if (isKind(kind)) {
    spec.texture = {
      kind,
      depth: amount('depth', DEPTH),
      size: amount('size', 1, SIZE_MIN, SIZE_MAX),
    };
  }
  const axis = AXES.find((a) => a === all.get('axis'));
  if (axis || number(all.get('bend')) !== undefined) {
    spec.curve = { axis: axis ?? 'vertical', amount: amount('bend', BEND, -1) };
  }
  if (number(all.get('lighting')) !== undefined) spec.reflect = amount('lighting', 0);
  const light = numbers(all.get('light'), 2);
  if (light) spec.light = [clamp(light[0]), clamp(light[1])];
  if (!image) return { spec, place: WHOLE };

  const named = all.get('blend') ?? '';
  const blend = Object.hasOwn(NAMES, named) ? NAMES[named] : given ? 'duotone' : 'none';
  spec.wash = {
    blend,
    amount: amount('strength', BLENDS[blend].amount),
    saturation: amount('saturation', 1, 0, SATURATION_MAX),
    blur: amount('blur', 1, 0, BLUR_MAX),
  };
  const [x, y] = numbers(all.get('position'), 2) ?? [0.5, 0.5];
  const place = {
    x: clamp(x),
    y: clamp(y),
    zoom: amount('zoom', 1, ZOOM_MIN, ZOOM_MAX),
    turn: around(number(all.get('rotation')) ?? 0),
  };
  return { spec, image, place };
}

const decoded = (text: string) => {
  try {
    return decodeURIComponent(text);
  } catch {
    return '';
  }
};

/** An older link's: the line with underscores for spaces, and where the light was. */
function readOld(text: string): Link | undefined {
  const [line, ...rest] = text.split('&');
  const spec = read(line.replaceAll('_', ' '));
  if (!spec) return undefined;
  delete spec.wash;
  const light = numbers(rest.find((part) => part.startsWith('light='))?.slice(6), 2);
  if (light) spec.light = [clamp(light[0]), clamp(light[1])];
  return { spec, place: WHOLE };
}

/** The wallpaper in an address: after its ?, or after the # of an older link, which goes first. */
export function readLink({
  search = '',
  hash,
}: {
  search?: string;
  hash: string;
}): Link | undefined {
  const old = hash.replace(/^#/, '');
  const query = search.replace(/^\?/, '');
  // Some apps send a link on with all of that part escaped.
  const either = (text: string) => readValues(text) ?? readValues(decoded(text));
  return either(old) ?? readOld(decoded(old)) ?? either(query);
}
