/** A page with the color wheel alone. `wheel.ts` has its math. */
import {
  css,
  cusp,
  mix,
  type Pick,
  parse,
  pick,
  pickColor,
  STRIP_C,
  STRIP_L,
  toe,
  turn,
} from '../../src/core/color';
import { put } from '../../src/pixels';
import { angleAt, at, disc, type Place, placeOf, within } from './wheel';

/** How far the ring is from one lightness and chroma all the way round, 0, to each hue's purest color, 1. */
const VIVID = 0.5;
/** Degrees the ring turns for each pixel scrolled. A mouse's notch is about 100. */
const SCROLL = 0.15;
/** The ring's inner radius as a share of its outer one, as `style.css` cuts it. */
const HOLE = 0.8;

const $ = <T extends HTMLElement>(selector: string) => document.querySelector<T>(selector)!;
const wheel = $('#wheel');
const hue = $('#hue');
const picker = $('#disc');
const canvas = $<HTMLCanvasElement>('canvas');
const output = $('output');

const first = parse('#d4ae86')!;
let chosen: Pick = pick(first, first.h);
/** Where the color is on the disc, kept because all of its top is white and all of its bottom black. */
let place = placeOf(chosen);
let drawn = Number.NaN;

function show() {
  const { l, vivid, h } = chosen;
  if (drawn !== h) {
    drawn = h;
    put(canvas, disc(h, canvas.width));
  }
  const color = pickColor(chosen);
  document.body.style.setProperty('--color', css(color));
  document.body.style.setProperty('--ink', toe(l) > 0.6 ? '#000' : '#fff');
  wheel.style.setProperty('--hue', `${h}deg`);
  picker.style.setProperty('--x', `${50 + 50 * place.x}%`);
  picker.style.setProperty('--y', `${50 - 50 * place.y}%`);
  picker.setAttribute('aria-valuenow', String(Math.round(l * 100)));
  picker.setAttribute(
    'aria-valuetext',
    `${Math.round(l * 100)}% light, ${Math.round(vivid * 100)}% of the most chroma`,
  );
  hue.setAttribute('aria-valuenow', String(Math.round(h)));
  hue.setAttribute('aria-valuetext', `${Math.round(h)} degrees`);
  output.textContent = `oklch(${l.toFixed(3)} ${color.c.toFixed(3)} ${h.toFixed(1)})`;
}

function move(to: Place) {
  place = within(to);
  chosen = at(place, chosen.h);
  show();
}

/** Turns the hue under the same point of the disc. */
function moveHue(h: number) {
  chosen = at(place, turn(h));
  show();
}

/** The part of the wheel a drag began on, which it keeps wherever it goes. */
let turning: boolean | undefined;
/** Where on the ring a drag last was, and whether it has yet turned it. */
let grip = { angle: 0, x: 0, y: 0, turned: false };

function drag(e: PointerEvent) {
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
  if (!turning) move({ x: x / inner, y: y / inner });
  else if (grip.turned || Math.hypot(x - grip.x, y - grip.y) > 3) {
    // The ring goes with the pointer, so the hue at the dot goes the other way.
    moveHue(chosen.h + grip.angle - angle);
    grip = { angle, x, y, turned: true };
  }
}

wheel.addEventListener('pointerdown', (e) => {
  if (e.button !== 0) return;
  wheel.setPointerCapture(e.pointerId);
  drag(e);
});
wheel.addEventListener('pointermove', (e) => {
  if (wheel.hasPointerCapture(e.pointerId)) drag(e);
});
wheel.addEventListener('lostpointercapture', () => {
  // A press that didn't turn the ring brings the hue under it to the dot.
  if (turning && !grip.turned) moveHue(chosen.h + grip.angle);
  turning = undefined;
});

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
    moveHue(chosen.h + pixels * SCROLL);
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
  move({ x: place.x + arrow[0] * step, y: place.y + arrow[1] * step });
});

hue.addEventListener('keydown', (e) => {
  const arrow = ARROWS[e.key];
  if (!arrow) return;
  e.preventDefault();
  moveHue(chosen.h + (arrow[0] + arrow[1]) * (e.shiftKey ? 10 : 1));
});

// Close together, since the purest colors turn sharply at P3's primaries.
const hues = Array.from({ length: 181 }, (_, i) => {
  const h = i * 2;
  return css(mix({ l: STRIP_L, c: STRIP_C, h }, { ...cusp(h), h }, VIVID));
});
hue.style.setProperty('--hues', `conic-gradient(from 90deg, ${hues.join(', ')})`);
show();
