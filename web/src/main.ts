import { colorAt, css, hues, type Oklch, pickColor, type Spec } from './core/color';
import type { Curve } from './core/curve';
import { read } from './core/line';
import { imageAddress, type Link, readLink, writeLink } from './core/link';
import { KIND_KEYS, type Kind } from './core/texture';
import { BLENDS, type Blend, OFFERED } from './core/wash';
import { Drawing } from './drawing';
import { Editor, type Effect, type Stop, type Type } from './editor';
import { type Layout, layout, PICKER_X, pickerTop } from './layout';
import { here, type Screen, screens } from './screens';
import { caught, ink, next, turned } from './sequence';
import { bent, percent, RANGES, Slider } from './slider';
import { touches } from './touch';
import type { Job } from './worker';

const $ = <T extends HTMLElement>(selector: string) => document.querySelector<T>(selector)!;
const $$ = (selector: string) => [...document.querySelectorAll<HTMLElement>(selector)];

const main = $('#editor');
const preview = $('#preview');
const surface = $('#touch');
const lamp = $('#lamp');
const picking = $<HTMLButtonElement>('#picking');
const panel = $('#picker');
const picker = $('#field');
const hue = $<HTMLInputElement>('#hue');
const type = $<HTMLSelectElement>('#type');
const kind = $<HTMLSelectElement>('#kind');
const axis = $<HTMLSelectElement>('#axis');
const blend = $<HTMLSelectElement>('#blend');
const screen = $<HTMLSelectElement>('#screen');
const file = $<HTMLInputElement>('#file');
const download = $<HTMLButtonElement>('#download');
const fill = $<HTMLButtonElement>('#full');
const close = $<HTMLButtonElement>('#close');
const alone = $<HTMLButtonElement>('#alone');
const problem = $('#problem');
const home = $('#home');
const edit = $<HTMLAnchorElement>('#edit');
const stops: Record<Stop, HTMLElement> = {
  top: $('#top'),
  middle: $('#middle'),
  bottom: $('#bottom'),
};
const effects: Record<Effect | 'color', HTMLButtonElement> = {
  color: $('#color'),
  photo: $('#image'),
  texture: $('#texture'),
  curve: $('#curve'),
  highlight: $('#lighting'),
};

const FIRST =
  'gradient 0.80000 0.15500 62.000 0.40000 0.13500 300.000 mid 0.66000 0.23500 12.000 0.500';

/** `/edit` is the editor, and any other address the wallpaper by itself. The page can be in a folder of another site. */
const opening = () => !/\/edit\/?$/.test(location.pathname);
const still = matchMedia('(prefers-reduced-motion: reduce)');

/** Whether the wallpaper fills the window, with the page's words on it and no editor. */
let opened = opening();
const given = readLink(location);
let editor = new Editor(given?.spec ?? (opened ? next() : (read(FIRST) as Spec)));
/** A link's image until it is here, so that the address keeps it. */
let coming: Link | undefined = given?.image ? given : undefined;
/** The effect the row is for; without one it is for the colors. */
let selected: Effect | undefined;
/** Whether the color picker is on the preview. */
let picked = true;
/** Whether the preview fills the window, with the controls over it. */
let full = false;
/** Whether the wallpaper is shown without the editor. */
let bare = false;

/** The wallpaper as the address has it. A photo from this device can't be in one. */
function address(): string {
  const { spec, look, photo, photoPlace } = editor;
  if (photo?.source) return `?${writeLink({ spec: look, image: photo.source, place: photoPlace })}`;
  if (coming?.image && !photo)
    return `?${writeLink({ ...coming, spec: { ...spec, wash: coming.spec.wash } })}`;
  return `?${writeLink({ spec, place: photoPlace })}`;
}

let telling = 0;
function tell(text = '') {
  problem.textContent = text;
  problem.hidden = !text;
  clearTimeout(telling);
  if (text) telling = window.setTimeout(tell, 8000);
}

// Showing. A change is only kept, and shown with any others at the next frame.

const drawing = new Drawing($<HTMLCanvasElement>('#picture'), $('#field canvas'), () =>
  tell("This browser can't show the wallpaper, but it can still be downloaded."),
);

let asked = false;
let saving = 0;
function ask() {
  if (asked) return;
  asked = true;
  requestAnimationFrame(() => {
    asked = false;
    show();
  });
}

/** Changes the editor, and has it shown. */
const change = (make: () => void) => () => {
  make();
  ask();
};

const attribute = (of: Element, name: string, value: string) => {
  if (of.getAttribute(name) !== value) of.setAttribute(name, value);
};
const property = (of: HTMLElement, name: string, value: string) => {
  if (of.style.getPropertyValue(name) !== value) of.style.setProperty(name, value);
};

function dot(of: HTMLElement, color: Oklch, letter = '') {
  const mark = of.querySelector<HTMLElement>('.dot')!;
  property(mark, '--color', css(color));
  property(mark, 'color', color.l > 0.66 ? '#000' : '#fff');
  if (mark.textContent !== letter) mark.textContent = letter;
}

const sliders = {
  strength: new Slider(
    $('[data-slider=strength]'),
    RANGES.strength,
    changing((amount) => {
      editor.strength = amount;
    }),
  ),
  blur: new Slider(
    $('[data-slider=blur]'),
    RANGES.blur,
    changing((blur) => {
      editor.blur = blur;
    }),
  ),
  depth: new Slider(
    $('[data-slider=depth]'),
    RANGES.depth,
    changing((depth) => editor.changeTexture({ depth })),
  ),
  size: new Slider(
    $('[data-slider=size]'),
    RANGES.size,
    changing((size) => {
      editor.size = size;
    }),
  ),
  curve: new Slider(
    $('[data-slider=curve]'),
    RANGES.curve,
    changing((amount) => {
      editor.curve = amount;
    }),
    bent,
  ),
  highlight: new Slider(
    $('[data-slider=highlight]'),
    RANGES.highlight,
    changing((amount) => {
      editor.highlight = amount;
    }),
  ),
};

function changing(make: (value: number) => void) {
  return (value: number) => {
    make(value);
    ask();
  };
}

/** How long each of the opening page's wallpapers is shown, and how long it takes to turn into the next. */
const HOLD = 5000;
const TURN = 3500;
/** How long a shuffle takes, which someone is waiting for. */
const SHUFFLE = 900;
/** The two wallpapers a turn is between, how long it takes, and when it began. */
let turning: { from: Spec; to: Spec; length: number; began?: number } | undefined;
/** Whether the wallpapers go on by themselves. */
let playing = false;
let holding = 0;

/** Goes on to the opening page's next wallpaper, or to `to`. */
function play(to = next(editor.spec), length = TURN) {
  clearTimeout(holding);
  turning = { from: editor.spec, to, length };
  ask();
}

/** Another wallpaper at once. A photo stays, in other colors. The sequence goes on after it, if it was. */
function shuffle() {
  if (editor.photo) {
    editor.randomize();
    return ask();
  }
  // From where a turn was going, whose texture may be half risen.
  play(next(turning?.to ?? editor.spec), still.matches ? 0 : SHUFFLE);
}
$('#shuffle').addEventListener('click', shuffle);

function stop() {
  playing = false;
  turning = undefined;
  clearTimeout(holding);
}

/** Takes the turn as far as it is by now. */
function turn() {
  if (!turning) return;
  const now = performance.now();
  // From its first frame, so a page in the background doesn't miss it.
  turning.began ??= now;
  const t = turning.length ? (now - turning.began) / turning.length : 1;
  editor.spec = turned(turning.from, turning.to, t);
  if (t < 1) return ask();
  turning = undefined;
  // An address with a wallpaper in it goes along with a shuffle.
  if (readLink(location)) history.replaceState(null, '', `./${address()}`);
  if (playing) holding = window.setTimeout(play, HOLD);
}

/** Where the preview is, and its corners. */
interface Frame {
  x: number;
  y: number;
  w: number;
  h: number;
  corner: number;
}
let framed: Frame | undefined;
/** What the preview is on its way from, between the whole window and its place in the editor. */
let gliding: { from: Frame; began: number } | undefined;
const GLIDE = 650;

/** Puts the preview at `goal`, or on its way there. */
function frame(goal: Frame) {
  let at = goal;
  if (gliding) {
    const t = Math.min((performance.now() - gliding.began) / GLIDE, 1);
    const left = (1 - t) ** 4;
    const { from } = gliding;
    const go = (key: keyof Frame) => goal[key] + (from[key] - goal[key]) * left;
    at = { x: go('x'), y: go('y'), w: go('w'), h: go('h'), corner: go('corner') };
    if (t < 1) ask();
    else gliding = undefined;
  }
  framed = at;
  const ratio = devicePixelRatio;
  const whole = (v: number) => Math.max(Math.round(v * ratio), 1);
  // Whole pixels, so that the drawing is shown as it is.
  pixels = { w: whole(at.w), h: whole(at.h) };
  property(preview, 'left', `${Math.round(at.x * ratio) / ratio}px`);
  property(preview, 'top', `${Math.round(at.y * ratio) / ratio}px`);
  property(preview, 'width', `${pixels.w / ratio}px`);
  property(preview, 'height', `${pixels.h / ratio}px`);
  property(preview, 'border-radius', `${at.corner}px`);
  main.toggleAttribute('data-gliding', Boolean(gliding));
}

/** Where everything is. Worked out again when the window, the picture's shape or the rows change, and never in a drag. */
let laid: Layout;
/** The preview in the display's pixels. */
let pixels = { w: 1, h: 1 };
let laidFor = '';

function place() {
  const { w, h, corner } = chosen();
  const rows =
    selected === 'texture' || selected === 'photo' || (!selected && editor.has('photo')) ? 2 : 1;
  const over = full || bare;
  const [across, down, ratio] = [innerWidth, innerHeight, devicePixelRatio];
  const key = [w, h, corner, rows, over, across, down, ratio].join();
  if (key === laidFor) return;
  laidFor = key;
  const pad = getComputedStyle($('#insets'));
  const [top, right, bottom, left] = [
    pad.paddingTop,
    pad.paddingRight,
    pad.paddingBottom,
    pad.paddingLeft,
  ].map(Number.parseFloat);
  laid = layout([across, down], { top, right, bottom, left }, [w, h], rows, over);
  const { buttons, controls, sheet } = laid;
  const put = (of: HTMLElement, x: number, y: number, w?: number, h?: number) => {
    Object.assign(of.style, {
      left: `${Math.round(x * ratio) / ratio}px`,
      top: `${Math.round(y * ratio) / ratio}px`,
    });
    if (w !== undefined) of.style.width = `${w}px`;
    if (h !== undefined) of.style.height = `${h}px`;
  };
  put($('#buttons'), buttons.x, buttons.y);
  main.style.setProperty('--button', `${buttons.size}px`);
  main.style.setProperty('--gap', `${buttons.gap}px`);
  put($('#controls'), controls.x, controls.y, controls.w, controls.h);
  put($('#sheet'), sheet.x, sheet.y, sheet.w, sheet.h);
  put(panel, PICKER_X, 0, laid.picker.w, laid.picker.h);
  main.style.setProperty('--name', across < 380 ? '84px' : '108px');
  main.toggleAttribute('data-full', over);
}

/** Shows what the editor holds, everywhere it shows. */
function show() {
  turn();
  const { spec, photo } = editor;
  place();
  const { preview: at } = laid;
  const round = full || bare ? 0 : chosen().corner * Math.min(at.w, at.h);
  frame(
    opened ? { x: 0, y: 0, w: innerWidth, h: innerHeight, corner: 0 } : { ...at, corner: round },
  );
  if (opened) {
    attribute(home, 'data-ink', ink(spec).ink);
    property(home, '--lowest', css(colorAt(spec, 1)));
    if (!turning) edit.href = `./edit${address()}`;
  }
  alone.hidden = !bare;
  for (const part of ['#buttons', '#sheet', '#controls']) $(part).hidden = bare;

  for (const [name, button] of Object.entries(effects)) {
    const effect = name === 'color' ? undefined : (name as Effect);
    const on = !effect || editor.has(effect);
    attribute(button, 'aria-pressed', String(effect === selected));
    button.toggleAttribute('data-on', on);
    const state = effect ? (on ? ' on' : ' off') : '';
    const says = button.querySelector('[data-state]')!;
    if (says.textContent !== state) says.textContent = state;
  }
  // Light shows only on a slope.
  effects.highlight.disabled = !editor.lights && !editor.has('highlight');
  effects.highlight.title = effects.highlight.disabled ? 'Lighting needs a texture or a bend' : '';
  for (const row of $$('[data-row]')) {
    const needs = row.dataset.with as Effect | undefined;
    row.hidden = row.dataset.row !== (selected ?? 'color') || Boolean(needs && !editor.has(needs));
  }

  if (selected) showEffect(selected);
  else showColors();
  $('#colors').hidden = Boolean(selected) || bare;
  surface.hidden = !selected || !editor.has(selected) || bare;

  drawing.show({
    spec: editor.look,
    photo: photo?.id,
    place: editor.photoPlace,
    ...pixels,
    hue: editor.pick.h,
  });
  clearTimeout(saving);
  if (opened) return;
  // Safari refuses more than 100 changes of address in 10 seconds.
  saving = window.setTimeout(() => {
    // Back from signing in, the address has what the feedback sheet has yet to read.
    if (/[#&]feedback_(token|error)=/.test(location.hash)) return;
    const now = address();
    // Without the # of an older link, which this takes the place of.
    if (now !== location.search || location.hash)
      history.replaceState(null, '', `${location.pathname}${now}`);
  }, 250);
}

function showColors() {
  const { spec, stop, pick, place, wash } = editor;
  const auto = editor.type === 'auto';
  const custom = editor.type === 'custom';
  type.value = editor.type;
  $<HTMLButtonElement>('#swap').disabled = editor.type === 'solid';
  blend.value = wash.blend;
  sliders.strength.show(wash.amount);

  const [low, high] = laid.middles;
  const middle = low + spec.bias * (high - low);
  const down: Record<Stop, number> = {
    top: auto ? laid.preview.h / 2 : laid.dots.top,
    middle,
    bottom: laid.dots.bottom,
  };
  attribute(stops.top, 'aria-label', auto ? 'Color' : 'Top color');
  stops.bottom.hidden = auto;
  stops.middle.hidden = !custom;
  for (const [name, button] of Object.entries(stops)) {
    attribute(button, 'aria-pressed', String(name === stop));
    property(button, 'top', `${down[name as Stop]}px`);
  }
  dot(stops.top, spec.first);
  // Auto's ends take long to work out, and it doesn't show them.
  if (!auto) dot(stops.bottom, editor.bottomColor, editor.type === 'solid' ? 'S' : '');
  if (custom) {
    dot(stops.middle, editor.middleColor, spec.mid ? '' : '+');
    const says = spec.mid ? `Middle color, ${percent(spec.bias)} down` : 'Add a middle color';
    attribute(stops.middle, 'aria-label', says);
  }

  attribute(picking, 'aria-label', picked ? 'Hide Color Picker' : 'Show Color Picker');
  attribute(picking, 'aria-expanded', String(picked));
  panel.toggleAttribute('data-away', !picked);
  property(panel, 'translate', `0 ${pickerTop(laid, down[stop])}px`);
  dot(picker, pickColor(pick));
  property(picker, '--x', percent(place.s));
  property(picker, '--y', percent(1 - place.v));
  attribute(picker, 'aria-valuenow', String(Math.round(place.v * 100)));
  const says = `${percent(place.v)} bright, ${percent(place.s)} saturated`;
  attribute(picker, 'aria-valuetext', says);
  if (hue.valueAsNumber !== pick.h) hue.valueAsNumber = pick.h;
  attribute(hue, 'aria-valuetext', `${Math.round(pick.h)} degrees`);
}

function showEffect(effect: Effect) {
  const { spec, photoPlace } = editor;
  const { texture, curve, reflect } = spec;
  // Only a texture blurs the photo.
  const photo = editor.has('photo');
  sliders.blur.show(editor.blur);
  sliders.blur.disable(!texture || !photo);
  $('#blur').title = texture || !photo ? '' : 'Blur needs a texture';
  // What is off keeps its row, for its switch.
  const on = editor.has(effect);
  $<HTMLInputElement>(`[data-switch=${effect}]`).checked = on;
  for (const slider of [sliders.depth, sliders.size]) slider.disable(!texture);
  sliders.curve.disable(!curve);
  sliders.highlight.disable(reflect === undefined);
  kind.disabled = !texture;
  axis.disabled = !curve;
  if (texture) {
    kind.value = texture.kind;
    sliders.depth.show(texture.depth);
    sliders.size.show(texture.size);
  }
  if (curve) {
    axis.value = curve.axis;
    sliders.curve.show(curve.amount);
  }
  if (reflect !== undefined) sliders.highlight.show(reflect);

  // A texture's size and a curve's bend have sliders, so only these two are moved by keys here.
  const says = (x: number, y: number) => `${percent(x)} across, ${percent(y)} down`;
  lamp.hidden = effect !== 'highlight';
  if (effect === 'highlight') {
    const [x, y] = editor.lamp;
    property(lamp, 'left', `${x * laid.preview.w}px`);
    property(lamp, 'top', `${y * laid.preview.h}px`);
    slides('Light', x, says(x, y));
  } else if (effect === 'photo') {
    const { x, y, zoom, turn } = photoPlace;
    const turned = turn ? `, turned ${Math.round(turn)}°`.replace('-', '−') : '';
    slides('Photo position', x, `${says(x, y)}, ${percent(zoom)} size${turned}`);
  } else {
    for (const name of ['role', 'tabindex', 'aria-label', 'aria-valuenow', 'aria-valuetext']) {
      surface.removeAttribute(name);
    }
  }
}

function slides(name: string, now: number, says: string) {
  attribute(surface, 'role', 'slider');
  attribute(surface, 'tabindex', '0');
  attribute(surface, 'aria-label', name);
  attribute(surface, 'aria-valuenow', String(Math.round(now * 100)));
  attribute(surface, 'aria-valuetext', says);
}

// The colors

$('#random').addEventListener(
  'click',
  change(() => editor.randomize()),
);
$('#swap').addEventListener(
  'click',
  change(() => editor.swap()),
);
type.addEventListener(
  'change',
  change(() => {
    editor.type = type.value as Type;
  }),
);
picking.addEventListener(
  'click',
  change(() => {
    picked = !picked;
  }),
);
const choose = (stop: Stop) =>
  change(() => {
    editor.choose(stop);
    picked = true;
  });
stops.top.addEventListener('click', choose('top'));
stops.bottom.addEventListener('click', choose('bottom'));

/** Follows a pointer from its press on `on` until it lifts. The box is `within`'s, measured once at the press. */
function drag(
  on: HTMLElement,
  within: HTMLElement,
  moved: (e: PointerEvent, box: DOMRect) => void,
  ended?: () => void,
) {
  let box: DOMRect;
  on.addEventListener('pointerdown', (e) => {
    if (e.button !== 0 || !e.isPrimary) return;
    on.setPointerCapture(e.pointerId);
    box = within.getBoundingClientRect();
    moved(e, box);
  });
  on.addEventListener('pointermove', (e) => {
    if (on.hasPointerCapture(e.pointerId)) moved(e, box);
  });
  on.addEventListener('lostpointercapture', () => ended?.());
}

drag(picker, picker, (e, box) => {
  editor.move({ s: (e.clientX - box.x) / box.width, v: 1 - (e.clientY - box.y) / box.height });
  ask();
});

/** How far each arrow key moves, right and up. */
const ARROWS: Record<string, [number, number]> = {
  ArrowLeft: [-1, 0],
  ArrowRight: [1, 0],
  ArrowUp: [0, 1],
  ArrowDown: [0, -1],
};

picker.addEventListener('keydown', (e) => {
  const arrow = ARROWS[e.key];
  if (!arrow) return;
  e.preventDefault();
  const step = e.shiftKey ? 0.1 : 0.02;
  const { s, v } = editor.place;
  editor.move({ s: s + arrow[0] * step, v: v + arrow[1] * step });
  ask();
});

hue.addEventListener(
  'input',
  change(() => editor.moveHue(hue.valueAsNumber)),
);

// The middle color's dot: up and down moves it, and a swipe sideways takes it off.
let from: { x: number; y: number } | undefined;
let sideways: boolean | undefined;
let slid = 0;
drag(
  stops.middle,
  preview,
  (e, box) => {
    from ??= { x: e.clientX, y: e.clientY };
    const [dx, dy] = [e.clientX - from.x, e.clientY - from.y];
    if (editor.stop !== 'middle') editor.choose('middle');
    if (sideways === undefined && Math.hypot(dx, dy) > 4) sideways = Math.abs(dx) > Math.abs(dy);
    if (sideways) {
      slid = dx;
      stops.middle.style.translate = `${dx}px`;
      stops.middle.style.opacity = String(1 - Math.min(Math.abs(dx) / 80, 0.6));
    } else if (sideways === false) {
      const [low, high] = laid.middles;
      editor.moveBias((e.clientY - box.y - low) / (high - low));
    }
    ask();
  },
  () => {
    if (Math.abs(slid) > 40) editor.removeMiddle();
    if (sideways === undefined) picked = true;
    from = undefined;
    sideways = undefined;
    slid = 0;
    stops.middle.style.translate = '';
    stops.middle.style.opacity = '';
    ask();
  },
);
stops.middle.addEventListener('click', () => {
  // A keyboard's click; a pointer's has chosen it already, or taken it off.
  if (stops.middle.matches(':focus-visible')) choose('middle')();
});
stops.middle.addEventListener('keydown', (e) => {
  if (e.key === 'ArrowUp' || e.key === 'ArrowDown') {
    e.preventDefault();
    editor.moveBias(editor.spec.bias + (e.key === 'ArrowDown' ? 0.02 : -0.02));
  } else if ((e.key === 'Delete' || e.key === 'Backspace') && editor.spec.mid) {
    editor.removeMiddle();
  } else return;
  ask();
});

// The effects

let loads = 0;
async function load(picture?: Blob | null, source?: string) {
  if (!picture) return;
  loads++;
  const own = loads;
  try {
    const photo = { ...(await drawing.load(picture)), source };
    // Another was chosen since.
    if (own !== loads) return;
    coming = undefined;
    if (opened) begin();
    editor.load(photo);
    selected = 'photo';
    tell();
  } catch (error) {
    console.error(error);
    tell("That file isn't a picture Artifact Wallpaper can read.");
  }
  ask();
}

/** An image from the web: from its own site if that lets a page read it, or by way of this one. */
async function fetched(address: string): Promise<Blob> {
  const from = async (url: string, how?: RequestInit) => {
    const response = await fetch(url, { signal: AbortSignal.timeout(30_000), ...how });
    if (!response.ok) throw new Error(`${response.status} from ${url}`);
    return response.blob();
  };
  try {
    return await from(address, { credentials: 'omit', referrerPolicy: 'no-referrer' });
  } catch {
    return from(`./image?url=${encodeURIComponent(address)}`);
  }
}

const MISSING = "The image couldn't be loaded from its address.";

/** Loads an image from an address that was pasted or dropped. */
async function bring(address: string) {
  const own = ++loads;
  try {
    const picture = await fetched(address);
    if (own === loads) await load(picture, address);
  } catch (error) {
    console.error(error);
    if (own === loads) tell(MISSING);
  }
}

/** Puts a link's image behind its colors, as the link has it. */
async function follow({ image, spec: { wash }, place }: Link) {
  if (!image || !wash) return;
  const own = ++loads;
  try {
    const photo = await drawing.load(await fetched(image));
    if (own !== loads) return;
    editor.show({ ...photo, source: image }, wash, place);
    coming = undefined;
    ask();
  } catch (error) {
    console.error(error);
    if (own === loads) tell(MISSING);
  }
}

/** The address of an image on another page, dragged or copied from there. */
const addressIn = (data: DataTransfer | null) =>
  imageAddress((data?.getData('text/uri-list') || data?.getData('text/plain'))?.trim());

const picture = (data: DataTransfer | null) =>
  [...(data?.files ?? [])].find((f) => f.type.startsWith('image/'));

$('#replace').addEventListener('click', () => file.click());
file.addEventListener('change', async () => {
  await load(file.files?.[0]);
  // So the same file can be chosen again.
  file.value = '';
});
document.addEventListener('dragover', (e) => e.preventDefault());
document.addEventListener('drop', (e) => {
  e.preventDefault();
  const address = addressIn(e.dataTransfer);
  const dropped = picture(e.dataTransfer) ?? e.dataTransfer?.files[0];
  if (dropped) load(dropped);
  else if (address) bring(address);
});
document.addEventListener('paste', (e) => {
  const address = addressIn(e.clipboardData);
  const pasted = picture(e.clipboardData);
  if (pasted) load(pasted);
  else if (address) bring(address);
});

// Choosing an effect that is off adds it.
for (const [name, button] of Object.entries(effects)) {
  const effect = name === 'color' ? undefined : (name as Effect);
  button.addEventListener('click', () => {
    if (effect) editor.add(effect);
    else picked = true;
    if (effect === 'photo' && !editor.has('photo')) return file.click();
    selected = effect;
    ask();
  });
}
for (const input of $$('[data-switch]') as HTMLInputElement[]) {
  const effect = input.dataset.switch as Effect;
  input.addEventListener(
    'change',
    change(() => (input.checked ? editor.add(effect) : editor.remove(effect))),
  );
}
$('#reset').addEventListener(
  'click',
  change(() => {
    // An image on its way belongs to the wallpaper that goes.
    loads++;
    coming = undefined;
    editor = new Editor(read(FIRST) as Spec);
    selected = undefined;
    picked = true;
  }),
);
kind.addEventListener(
  'change',
  change(() => editor.changeTexture({ kind: kind.value as Kind })),
);
axis.addEventListener(
  'change',
  change(() => editor.bend(axis.value as Curve['axis'])),
);
blend.addEventListener(
  'change',
  change(() => {
    editor.blend = blend.value as Blend;
  }),
);
touches(surface, () => ({ editor, effect: selected }), ask);

// The picture

const sizes = screens();
const label = ({ name, w, h }: Screen) => `${name}, ${w} × ${h}`;
/** The size chosen, this screen's as it was last measured. */
const chosen = () => sizes[screen.selectedIndex];
/** Measures this screen again: the window can move to another. */
function measure() {
  sizes[0] = here();
  screen.options[0].text = label(sizes[0]);
}

/** Draws the picture at the size chosen, away from the page. A worker of its own gives its memory back when it is done. */
function make(): Promise<Blob> {
  const { w, h } = chosen();
  const job: Job = { spec: editor.look, w, h, photo: editor.photo?.file, place: editor.photoPlace };
  const worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' });
  return new Promise<Blob>((done, failed) => {
    worker.onmessage = ({ data }: MessageEvent<Blob | { failed: string }>) =>
      data instanceof Blob ? done(data) : failed(new Error(data.failed));
    worker.onerror = failed;
    worker.postMessage(job);
  }).finally(() => worker.terminate());
}

/** On a phone, the share sheet, which can save to Photos. True once it has been shown. */
async function share(made: File): Promise<boolean> {
  if (!matchMedia('(pointer: coarse)').matches || !navigator.canShare?.({ files: [made] }))
    return false;
  try {
    await navigator.share({ files: [made] });
    return true;
  } catch (error) {
    // Put away without a choice. Anything else, such as too long since the tap, is downloaded.
    return (error as Error).name === 'AbortError';
  }
}

/** Downloads the wallpaper as it is at the press of `button`, however it changes while it is drawn. */
async function save(button: HTMLButtonElement) {
  button.disabled = true;
  tell();
  try {
    measure();
    const { w, h } = chosen();
    const made = new File([await make()], `Artifact Wallpaper ${w}x${h}.png`, {
      type: 'image/png',
    });
    if (await share(made)) return;
    const link = document.createElement('a');
    link.href = URL.createObjectURL(made);
    link.download = made.name;
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 60_000);
  } catch (error) {
    console.error(error);
    tell("The wallpaper wasn't saved.");
  } finally {
    button.disabled = false;
  }
}
for (const button of [download, $<HTMLButtonElement>('#save')]) {
  button.addEventListener('click', () => save(button));
}

screen.addEventListener('change', ask);

// The page

/** Goes between the opening page and the editor, with the focus on what goes the other way or on. */
function go(open: boolean, keys: boolean) {
  stop();
  opened = open;
  bare = false;
  document.documentElement.toggleAttribute('data-home', open);
  home.inert = !open;
  main.inert = open;
  if (framed && !still.matches) gliding = { from: framed, began: performance.now() };
  show();
  (open ? edit : effects.color).focus({ focusVisible: keys, preventScroll: true } as FocusOptions);
}

/** Edits the wallpaper that is showing, as it is, a turn half done too. */
function begin(keys = false) {
  if (!editor.photo) editor = new Editor(caught(editor.spec));
  history.pushState(null, '', `./edit${address()}`);
  go(false, keys);
}
edit.addEventListener('click', (e) => {
  // Another tab opens the link.
  if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
  e.preventDefault();
  begin(edit.matches(':focus-visible'));
});
addEventListener('popstate', () => {
  arrive(readLink(location));
  if (opening() !== opened) go(!opened, false);
});

fill.addEventListener('click', () => {
  full = !full;
  const name = full ? 'Inset Preview' : 'Full Screen Preview';
  fill.title = name;
  fill.setAttribute('aria-label', name);
  ask();
});

/** Shows the wallpaper by itself, or the editor again, with the focus on what undoes it. */
function lone(next: boolean, keys: boolean) {
  bare = next;
  show();
  (bare ? alone : close).focus({ focusVisible: keys } as FocusOptions);
}
close.addEventListener('click', () => lone(true, close.matches(':focus-visible')));
alone.addEventListener('click', () => lone(false, alone.matches(':focus-visible')));
addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && bare) lone(false, true);
});
addEventListener('resize', () => {
  measure();
  ask();
});
// An older link, put in the address of a page that is open.
addEventListener('hashchange', () => arrive(readLink({ hash: location.hash })));

/** Shows the wallpaper the address has come to, unless it is the one here. */
function arrive(link?: Link) {
  if (!link || `?${writeLink(link)}` === address()) return;
  stop();
  loads++;
  coming = link.image ? link : undefined;
  editor = new Editor(link.spec);
  follow(link);
  selected = undefined;
  ask();
}

kind.append(...KIND_KEYS.map((key) => new Option(key[0].toUpperCase() + key.slice(1), key)));
blend.append(...OFFERED.map((key) => new Option(BLENDS[key].label, key)));
screen.append(...sizes.map((size) => new Option(label(size))));
const strip = hues(0.15).map(css);
const inset = 'var(--bar) / 2';
hue.style.setProperty(
  '--hues',
  `linear-gradient(to right, ${strip.map((c, i) => `${c} calc(${inset} + (100% - var(--bar)) * ${i / (strip.length - 1)})`).join(', ')})`,
);
home.inert = !opened;
main.inert = opened;
// A wallpaper in the address stays, and so does one made here.
if (opened && !given && !still.matches) {
  const to = editor.spec;
  // The first texture rises out of its colors, once its tile is drawn.
  editor.spec = { ...to, texture: undefined };
  playing = true;
  play(to);
}
show();
if (given) follow(given);
