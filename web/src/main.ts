import { css, cusp, mix, type Oklch, pickColor, type Spec, STRIP_C, STRIP_L } from './core/color';
import { type Curve, needs } from './core/curve';
import { read, write } from './core/line';
import { KIND_KEYS, type Kind } from './core/texture';
import { BLENDS, type Blend, OFFERED } from './core/wash';
import { angleAt, disc } from './core/wheel';
import { Editor, type Stop, type Type } from './editor';
import { cover, put } from './pixels';
import { photoFrom, Renderer } from './renderer';
import { here, type Screen, screens } from './screens';
import type { Job } from './worker';

const $ = <T extends HTMLElement>(selector: string) => document.querySelector<T>(selector)!;

const panel = $('#panel');
const toggle = $<HTMLButtonElement>('#toggle');
const preview = $('#preview');
const wheel = $('#wheel');
const picker = $('#disc');
const hue = $('#hue');
const type = $<HTMLSelectElement>('#type');
const kind = $<HTMLSelectElement>('#kind');
const axis = $<HTMLSelectElement>('#axis');
const blend = $<HTMLSelectElement>('#blend');
const screen = $<HTMLSelectElement>('#screen');
const file = $<HTMLInputElement>('#file');
const download = $<HTMLButtonElement>('#download');
const problem = $('#problem');
const stops: Record<Stop, HTMLElement> = {
  top: $('#top'),
  middle: $('#middle'),
  bottom: $('#bottom'),
};

const FIRST =
  'gradient 0.80000 0.15500 62.000 0.40000 0.13500 300.000 mid 0.66000 0.23500 12.000 0.500';

/** The address keeps the colors and texture as the line the apps keep, its spaces as underscores. A photo stays on this device. */
const kept = (): Spec | undefined => {
  const spec = read(decodeURIComponent(location.hash.slice(1)).replaceAll('_', ' '));
  return spec && { ...spec, wash: undefined };
};

let editor = new Editor(kept() ?? (read(FIRST) as Spec));

function tell(text = '') {
  problem.textContent = text;
  problem.hidden = !text;
}

// Drawing

let backdrop: Renderer | undefined;
let small: Renderer | undefined;
try {
  backdrop = new Renderer($<HTMLCanvasElement>('#backdrop'), redraw);
  small = new Renderer($<HTMLCanvasElement>('#preview canvas'), redraw);
} catch (error) {
  console.error(error);
  tell("This browser can't show the wallpaper, but it can still be downloaded.");
}

let asked = false;
function redraw() {
  if (asked) return;
  asked = true;
  requestAnimationFrame(() => {
    asked = false;
    const ratio = devicePixelRatio;
    const pixels = (v: number) => Math.round(v * ratio);
    const { look, photo } = editor;
    backdrop?.draw(look, photo, pixels(innerWidth), pixels(innerHeight));
    small?.draw(look, photo, pixels(preview.clientWidth), pixels(preview.clientHeight));
  });
}

let discHue = Number.NaN;
let saving = 0;

const percent = (v: number) => `${Math.round(v * 100)}%`;

function dot(of: HTMLElement, color: Oklch, letter = '') {
  const mark = of.querySelector<HTMLElement>('.dot')!;
  mark.style.setProperty('--color', css(color));
  mark.style.color = color.l > 0.66 ? '#000' : '#fff';
  mark.textContent = letter;
}

function slider(id: string, value: number | undefined) {
  const row = $(id);
  row.hidden = value === undefined;
  if (value === undefined) return;
  const input = row.querySelector('input')!;
  if (input.valueAsNumber !== value) input.valueAsNumber = value;
  row.querySelector('output')!.textContent = percent(value);
}

/** Shows what the editor holds, everywhere it shows. */
function show() {
  const { spec, stop, pick, place, photo, texture, wash } = editor;
  const custom = editor.type === 'custom';
  type.value = editor.type;

  stops.top.toggleAttribute('data-whole', editor.type === 'auto');
  stops.top.setAttribute('aria-label', editor.type === 'auto' ? 'Color' : 'Top color');
  stops.bottom.hidden = editor.type === 'auto';
  stops.middle.hidden = !custom;
  for (const [name, button] of Object.entries(stops)) {
    button.setAttribute('aria-pressed', String(name === stop));
  }
  dot(stops.top, spec.first);
  dot(stops.bottom, editor.bottomColor, editor.type === 'solid' ? 'S' : '');
  if (custom) {
    dot(stops.middle, editor.middleColor, spec.mid ? '' : '+');
    stops.middle.style.setProperty('--bias', String(spec.bias));
    stops.middle.setAttribute(
      'aria-label',
      spec.mid ? `Middle color, ${percent(spec.bias)} down` : 'Add a middle color',
    );
  }

  const color = pickColor(pick);
  if (discHue !== pick.h) {
    discHue = pick.h;
    const canvas = picker.querySelector('canvas')!;
    put(canvas, disc(pick.h, canvas.width));
  }
  dot(picker, color);
  picker.style.setProperty('--x', `${50 + 50 * place.x}%`);
  picker.style.setProperty('--y', `${50 - 50 * place.y}%`);
  picker.setAttribute('aria-valuenow', String(Math.round(pick.l * 100)));
  picker.setAttribute(
    'aria-valuetext',
    `${percent(pick.l)} light, ${percent(pick.vivid)} of the most chroma`,
  );
  wheel.style.setProperty('--hue', `${pick.h}deg`);
  hue.setAttribute('aria-valuenow', String(Math.round(pick.h)));
  hue.setAttribute('aria-valuetext', `${Math.round(pick.h)} degrees`);

  $('#photo').setAttribute('aria-pressed', String(Boolean(photo)));
  $('#texture').setAttribute('aria-pressed', String(Boolean(texture)));
  $('#remove').hidden = !photo && !texture;
  $('#kind-menu').hidden = !texture;
  $('#blend-menu').hidden = !photo;
  if (texture) kind.value = texture.kind;
  blend.value = wash.blend;
  slider('#strength', photo && wash.amount);
  slider('#depth', texture?.depth);
  slider('#size', texture?.size);
  const { curve } = spec;
  axis.value = curve?.axis ?? '';
  slider('#curve', curve?.amount);
  slider('#reflect', photo ? undefined : (spec.reflect ?? 0));
  $('#curve input').setAttribute(
    'aria-valuetext',
    `${percent(Math.abs(curve?.amount ?? 0))} ${(curve?.amount ?? 0) < 0 ? 'concave' : 'convex'}`,
  );

  redraw();
  clearTimeout(saving);
  // Safari refuses more than 100 changes of address in 10 seconds.
  saving = window.setTimeout(() => {
    history.replaceState(null, '', `#${write(editor.spec).replaceAll(' ', '_')}`);
  }, 250);
}

/** Sizes the preview to the shape of the picture, and the panel to the preview. */
function shape() {
  const { w, h } = chosen();
  const narrow = innerWidth < 640;
  const tall = Math.min(Math.max(innerHeight - 330, 110), narrow && w > h ? 130 : 200);
  const across = Math.max((tall * w) / h, 104);
  preview.style.setProperty('--w', `${across}px`);
  panel.style.setProperty('--h', `${tall}px`);
  panel.style.setProperty('--panel', `${Math.max(across + 330, 440)}px`);
  redraw();
}

/** Changes the editor, then shows it. */
const change = (make: () => void) => () => {
  make();
  show();
};

// The colors

$('#random').addEventListener(
  'click',
  change(() => editor.randomize()),
);
type.addEventListener(
  'change',
  change(() => {
    editor.type = type.value as Type;
  }),
);
stops.top.addEventListener(
  'click',
  change(() => editor.choose('top')),
);
stops.bottom.addEventListener(
  'click',
  change(() => editor.choose('bottom')),
);

/** The ring's inner radius as a share of its outer one, as `.hue` cuts it. */
const HOLE = 0.8;

/** Follows a pointer from its press on `on` until it lifts. */
function drag(on: HTMLElement, moved: (e: PointerEvent) => void, ended?: () => void) {
  on.addEventListener('pointerdown', (e) => {
    if (e.button !== 0) return;
    on.setPointerCapture(e.pointerId);
    moved(e);
  });
  on.addEventListener('pointermove', (e) => {
    if (on.hasPointerCapture(e.pointerId)) moved(e);
  });
  on.addEventListener('lostpointercapture', () => ended?.());
}

/** The part of the wheel a drag began on, which it keeps wherever it goes. */
let turning: boolean | undefined;
/** Where on the ring a drag last was, and whether it has yet turned it. */
let grip = { angle: 0, x: 0, y: 0, turned: false };
drag(
  wheel,
  (e) => {
    const box = wheel.getBoundingClientRect();
    const inner = picker.clientWidth / 2;
    const x = e.clientX - box.x - box.width / 2;
    const y = box.y + box.height / 2 - e.clientY;
    const angle = angleAt({ x, y });
    if (turning === undefined) {
      // The gap between the two belongs half to each.
      turning = Math.hypot(x, y) > (inner + (box.width / 2) * HOLE) / 2;
      grip = { angle, x, y, turned: false };
    }
    if (!turning) editor.move({ x: x / inner, y: y / inner });
    else if (grip.turned || Math.hypot(x - grip.x, y - grip.y) > 3) {
      // The ring goes with the pointer, so the hue at the dot goes the other way.
      editor.moveHue(editor.pick.h + grip.angle - angle);
      grip = { angle, x, y, turned: true };
    }
    show();
  },
  () => {
    // A press that didn't turn the ring brings the hue under it to the dot.
    if (turning && !grip.turned) {
      editor.moveHue(editor.pick.h + grip.angle);
      show();
    }
    turning = undefined;
  },
);

/** Degrees the ring turns for each pixel scrolled. A mouse's notch is about 100. */
const SCROLL = 0.15;

wheel.addEventListener(
  'wheel',
  (e) => {
    // A pinch comes as a scroll with Control held, and is the browser's zoom.
    if (e.ctrlKey) return;
    e.preventDefault();
    if (turning !== undefined) return;
    const by = Math.abs(e.deltaY) >= Math.abs(e.deltaX) ? e.deltaY : e.deltaX;
    const pixels = e.deltaMode === WheelEvent.DOM_DELTA_PIXEL ? by : by * 16;
    // Scrolling down moves the ring up at the dot, as it would a page.
    editor.moveHue(editor.pick.h + pixels * SCROLL);
    show();
  },
  { passive: false },
);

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
  const { x, y } = editor.place;
  editor.move({ x: x + arrow[0] * step, y: y + arrow[1] * step });
  show();
});

hue.addEventListener('keydown', (e) => {
  const arrow = ARROWS[e.key];
  if (!arrow) return;
  e.preventDefault();
  editor.moveHue(editor.pick.h + (arrow[0] + arrow[1]) * (e.shiftKey ? 10 : 1));
  show();
});

// The middle color's dot: up and down moves it, and a swipe sideways takes it off.
let from: { x: number; y: number } | undefined;
let sideways: boolean | undefined;
let slid = 0;
drag(
  stops.middle,
  (e) => {
    from ??= { x: e.clientX, y: e.clientY };
    const [dx, dy] = [e.clientX - from.x, e.clientY - from.y];
    if (editor.stop !== 'middle') editor.choose('middle');
    if (sideways === undefined && Math.hypot(dx, dy) > 4) sideways = Math.abs(dx) > Math.abs(dy);
    if (sideways) {
      slid = dx;
      stops.middle.style.setProperty('--slide', `${dx}px`);
      stops.middle.style.opacity = String(1 - Math.min(Math.abs(dx) / 80, 0.6));
    } else if (sideways === false) {
      const box = preview.getBoundingClientRect();
      editor.moveBias((e.clientY - box.y) / box.height);
    }
    show();
  },
  () => {
    if (Math.abs(slid) > 40) editor.removeMiddle();
    from = undefined;
    sideways = undefined;
    slid = 0;
    stops.middle.style.removeProperty('--slide');
    stops.middle.style.opacity = '';
    show();
  },
);
stops.middle.addEventListener(
  'click',
  change(() => {
    // A keyboard's click; a pointer's has chosen it already, or taken it off.
    if (document.activeElement === stops.middle && stops.middle.matches(':focus-visible')) {
      editor.choose('middle');
    }
  }),
);
stops.middle.addEventListener('keydown', (e) => {
  if (e.key === 'ArrowUp' || e.key === 'ArrowDown') {
    e.preventDefault();
    editor.moveBias(editor.spec.bias + (e.key === 'ArrowDown' ? 0.02 : -0.02));
  } else if ((e.key === 'Delete' || e.key === 'Backspace') && editor.spec.mid) {
    editor.removeMiddle();
  } else return;
  show();
});

// The photo and the texture

async function load(picture?: Blob | null) {
  if (!picture) return;
  try {
    editor.load(photoFrom(await createImageBitmap(picture)));
    tell();
  } catch (error) {
    console.error(error);
    tell("That file isn't a picture Artifact Wallpaper can read.");
  }
  show();
}

const picture = (data: DataTransfer | null) =>
  [...(data?.files ?? [])].find((f) => f.type.startsWith('image/'));

$('#photo').addEventListener('click', () => file.click());
file.addEventListener('change', async () => {
  await load(file.files?.[0]);
  // So the same file can be chosen again.
  file.value = '';
});
document.addEventListener('dragover', (e) => e.preventDefault());
document.addEventListener('drop', (e) => {
  e.preventDefault();
  load(picture(e.dataTransfer) ?? e.dataTransfer?.files[0]);
});
document.addEventListener('paste', (e) => load(picture(e.clipboardData)));

$('#texture').addEventListener(
  'click',
  change(() => {
    if (!editor.texture) editor.addTexture();
  }),
);
$('#remove').addEventListener(
  'click',
  change(() => {
    editor.remove();
    // The button that had the focus goes with what it removed.
    $('#photo').focus({ focusVisible: false } as FocusOptions);
  }),
);
kind.addEventListener(
  'change',
  change(() => editor.changeTexture({ kind: kind.value as Kind })),
);
axis.addEventListener(
  'change',
  change(() => editor.bend((axis.value || undefined) as Curve['axis'] | undefined)),
);
blend.addEventListener(
  'change',
  change(() => {
    editor.blend = blend.value as Blend;
  }),
);

const slide = (id: string, set: (value: number) => void) => {
  const input = $<HTMLInputElement>(`${id} input`);
  input.addEventListener(
    'input',
    change(() => set(input.valueAsNumber)),
  );
};
slide('#strength', (amount) => {
  editor.strength = amount;
});
slide('#depth', (depth) => editor.changeTexture({ depth }));
slide('#reflect', (amount) => {
  editor.reflect = amount;
});
slide('#curve', (amount) => {
  editor.curve = amount;
});
slide('#size', (size) => editor.changeTexture({ size }));

// The picture

const sizes = screens();
const label = ({ name, w, h }: Screen) => `${name}, ${w} × ${h}`;
/** The size chosen, this screen's measured again. */
const chosen = () => {
  sizes[0] = here();
  screen.options[0].text = label(sizes[0]);
  return sizes[screen.selectedIndex];
};

/** Draws the picture at the size chosen, away from the page. A worker of its own gives its memory back when it is done. */
function make(): Promise<Blob> {
  const { w, h } = chosen();
  const { look: spec, photo } = editor;
  const job: Job = { spec, w, h, photo: photo && cover(photo.bitmap, ...needs(spec.curve, w, h)) };
  const worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' });
  return new Promise<Blob>((done, failed) => {
    worker.onmessage = ({ data }: MessageEvent<Blob>) => done(data);
    worker.onerror = failed;
    worker.postMessage(job, job.photo ? [job.photo.buffer] : []);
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

download.addEventListener('click', async () => {
  download.disabled = true;
  tell();
  try {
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
    download.disabled = false;
  }
});

screen.addEventListener('change', shape);

// The page

toggle.addEventListener('click', () => {
  const away = panel.toggleAttribute('data-away');
  toggle.setAttribute('aria-expanded', String(!away));
});
addEventListener('resize', shape);
addEventListener('hashchange', () => {
  const spec = kept();
  if (!spec || write(spec) === write(editor.spec)) return;
  editor.photo?.bitmap.close();
  editor = new Editor(spec);
  show();
});

kind.append(...KIND_KEYS.map((key) => new Option(key[0].toUpperCase() + key.slice(1), key)));
blend.append(...OFFERED.map((key) => new Option(BLENDS[key].label, key)));
screen.append(...sizes.map((size) => new Option(label(size))));
// Halfway from one lightness and chroma all the way round to each hue's purest color, which alone is too vivid.
// Close together, since the purest turn sharply at P3's primaries.
const EVEN = { l: STRIP_L, c: STRIP_C, h: 0 };
const hues = Array.from({ length: 181 }, (_, i) => {
  const h = i * 2;
  return css(mix({ ...EVEN, h }, { ...cusp(h), h }, 0.5));
});
hue.style.setProperty('--hues', `conic-gradient(from 90deg, ${hues.join(', ')})`);
shape();
show();
