import { css, field, hues, type Oklch, pickColor, type Spec } from './core/color';
import { type Curve, needs } from './core/curve';
import { read, write } from './core/line';
import { KIND_KEYS, type Kind } from './core/texture';
import { BLENDS, type Blend, OFFERED } from './core/wash';
import { Editor, type Stop, type Type } from './editor';
import { cover, put } from './pixels';
import { photoFrom, Renderer } from './renderer';
import { here, type Screen, screens } from './screens';
import type { Job } from './worker';

const $ = <T extends HTMLElement>(selector: string) => document.querySelector<T>(selector)!;

const panel = $('#panel');
const toggle = $<HTMLButtonElement>('#toggle');
const preview = $('#preview');
const picker = $('#field');
const hue = $<HTMLInputElement>('#hue');
const type = $<HTMLSelectElement>('#type');
const kind = $<HTMLSelectElement>('#kind');
const axis = $<HTMLSelectElement>('#axis');
const blend = $<HTMLSelectElement>('#blend');
const screen = $<HTMLSelectElement>('#screen');
const file = $<HTMLInputElement>('#file');
const download = $<HTMLButtonElement>('#download');
const problem = $('#problem');
const adds = {
  photo: $<HTMLButtonElement>('#add-photo'),
  texture: $<HTMLButtonElement>('#add-texture'),
  curve: $<HTMLButtonElement>('#add-curve'),
  highlight: $<HTMLButtonElement>('#add-highlight'),
};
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

let fieldHue = Number.NaN;
let saving = 0;

const percent = (v: number) => `${Math.round(v * 100)}%`;

function dot(of: HTMLElement, color: Oklch, letter = '') {
  const mark = of.querySelector<HTMLElement>('.dot')!;
  mark.style.setProperty('--color', css(color));
  mark.style.color = color.l > 0.66 ? '#000' : '#fff';
  mark.textContent = letter;
}

/** Shows the row of an effect there is, and hides one there isn't. */
function row(id: string, value: number | undefined, says = percent) {
  const row = $(id);
  row.hidden = value === undefined;
  if (value === undefined) return;
  const input = row.querySelector('input')!;
  if (input.valueAsNumber !== value) input.valueAsNumber = value;
  input.title = says(value);
  input.setAttribute('aria-valuetext', says(value));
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
  if (fieldHue !== pick.h) {
    fieldHue = pick.h;
    put(picker.querySelector('canvas')!, field(pick.h, 96, 72));
  }
  dot(picker, color);
  picker.style.setProperty('--x', percent(place.s));
  picker.style.setProperty('--y', percent(1 - place.v));
  picker.setAttribute('aria-valuenow', String(Math.round(place.v * 100)));
  picker.setAttribute(
    'aria-valuetext',
    `${percent(place.v)} bright, ${percent(place.s)} saturated`,
  );
  if (hue.valueAsNumber !== pick.h) hue.valueAsNumber = pick.h;
  hue.setAttribute('aria-valuetext', `${Math.round(pick.h)} degrees`);

  $<HTMLButtonElement>('#swap').disabled = editor.type === 'solid';

  const { curve, reflect } = spec;
  if (texture) kind.value = texture.kind;
  blend.value = wash.blend;
  if (curve) axis.value = curve.axis;
  row('#curve', curve?.amount, (v) => `${percent(Math.abs(v))} ${v < 0 ? 'concave' : 'convex'}`);
  row('#strength', photo && wash.amount);
  row('#depth', texture?.depth);
  row('#size', texture?.size);
  row('#highlight', reflect);
  // An effect moves up from the row of those to add.
  adds.photo.hidden = Boolean(photo);
  adds.texture.hidden = Boolean(texture);
  adds.curve.hidden = Boolean(curve);
  adds.highlight.hidden = reflect !== undefined;
  // Light shows on a slope, and a flat sheet has none.
  adds.highlight.disabled = !texture && !curve;
  const does = adds.highlight.disabled ? 'Highlight needs a texture or a curve' : 'Add Highlight';
  adds.highlight.title = does;
  adds.highlight.setAttribute('aria-label', does);
  $('#effects').hidden = !(photo || texture || curve || reflect !== undefined);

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
  const tall = Math.min(Math.max(innerHeight - 280, 110), narrow && w > h ? 130 : 200);
  const across = Math.max((tall * w) / h, 104);
  preview.style.setProperty('--w', `${across}px`);
  panel.style.setProperty('--h', `${tall}px`);
  panel.style.setProperty('--panel', `${across + 248}px`);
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
stops.top.addEventListener(
  'click',
  change(() => editor.choose('top')),
);
stops.bottom.addEventListener(
  'click',
  change(() => editor.choose('bottom')),
);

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

drag(picker, (e) => {
  const box = picker.getBoundingClientRect();
  editor.move({ s: (e.clientX - box.x) / box.width, v: 1 - (e.clientY - box.y) / box.height });
  show();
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
  show();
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

for (const button of [adds.photo, $('#replace')])
  button.addEventListener('click', () => file.click());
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

/** Adds an effect from its button and takes it off from its row. The focus goes with it, since each hides what was pressed. */
function effect(add: HTMLElement, id: string, put: (() => void) | undefined, off: () => void) {
  const less = $(`${id} .less`);
  if (put) {
    add.addEventListener('click', () => {
      put();
      show();
      $(`${id} input`).focus({ focusVisible: false } as FocusOptions);
    });
  }
  less.addEventListener('click', () => {
    off();
    show();
    // Highlight's button is off with nothing left to light.
    const next = add.matches(':disabled') ? $('#random') : add;
    next.focus({ focusVisible: false } as FocusOptions);
  });
}
effect(adds.photo, '#strength', undefined, () => editor.removePhoto());
effect(
  adds.texture,
  '#depth',
  () => editor.addTexture(),
  () => editor.removeTexture(),
);
effect(
  adds.curve,
  '#curve',
  () => editor.bend('vertical'),
  () => editor.bend(),
);
effect(
  adds.highlight,
  '#highlight',
  () => editor.addHighlight(),
  () => {
    editor.highlight = undefined;
  },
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
slide('#highlight', (amount) => {
  editor.highlight = amount;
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
  $('#save').toggleAttribute('data-away', away);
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
const strip = hues(0.15).map(css);
const inset = 'var(--bar) / 2';
hue.style.setProperty(
  '--hues',
  `linear-gradient(to right, ${strip.map((c, i) => `${c} calc(${inset} + (100% - var(--bar)) * ${i / (strip.length - 1)})`).join(', ')})`,
);
shape();
show();
