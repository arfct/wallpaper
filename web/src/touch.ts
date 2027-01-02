/**
 * Changes the effect selected with a pointer or two on the preview: a texture's
 * size, a curve's bend, where the light is, and the photo's place, size and turn.
 * After the Apple app's `PreviewTouch.swift`.
 */
import type { PhotoPlace, Size } from './core/place';
import type { Editor, Effect } from './editor';

/** How far a pointer goes before it is a drag, in pixels. */
const DRAG = 6;
/** How far each arrow key moves, right and down. */
const ARROWS: Record<string, Size> = {
  ArrowLeft: [-1, 0],
  ArrowRight: [1, 0],
  ArrowUp: [0, -1],
  ArrowDown: [0, 1],
};

/** What a drag or pinch began from. */
interface Start {
  at: Size;
  spread: number;
  /** The way from one pointer of a pinch to the other, in degrees. */
  way: number;
  size: number;
  bend: number;
  place: PhotoPlace;
  /** Whether a drag that bends goes sideways. */
  sideways: boolean;
}

const far = (x: number, y: number) => Math.hypot(x, y);

/** `now` is the editor and its selected effect. `changed` is called after each change. */
export function touches(
  surface: HTMLElement,
  now: () => { editor: Editor; effect?: Effect },
  changed: () => void,
) {
  const down = new Map<number, Size>();
  let box = new DOMRect();
  /** Where the first pointer was when it came down, or when another came or went. */
  let origin: Size = [0, 0];
  let start: Start | undefined;

  const begin = (at: Size, spread = 0, way = 0): Start => {
    const { editor } = now();
    return {
      at,
      spread,
      way,
      size: editor.size,
      bend: editor.spec.curve?.amount ?? 0,
      place: editor.photoPlace,
      sideways: false,
    };
  };

  function pinch(a: Size, b: Size) {
    const { editor, effect } = now();
    const spread = Math.max(far(a[0] - b[0], a[1] - b[1]), 1);
    const way = (Math.atan2(b[1] - a[1], b[0] - a[0]) * 180) / Math.PI;
    start ??= begin([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], spread, way);
    const times = spread / start.spread;
    if (effect === 'texture') editor.size = start.size * times;
    else editor.pinchPhoto(start.place, times, way - start.way, start.at, [box.width, box.height]);
    changed();
  }

  function drag(at: Size) {
    const { editor, effect } = now();
    const { width: w, height: h } = box;
    if (effect === 'highlight') {
      editor.lamp = [at[0] / w, at[1] / h];
      changed();
      return;
    }
    if (!start) {
      const [dx, dy] = [at[0] - origin[0], at[1] - origin[1]];
      if (far(dx, dy) < DRAG) return;
      const sideways = Math.abs(dx) > Math.abs(dy);
      // Another way of bending starts from flat. A ball and a pillow bend both ways, so stay as they are.
      if (effect === 'curve') editor.turn(sideways ? 'horizontal' : 'vertical');
      start = { ...begin(at), sideways };
    }
    const [dx, dy] = [at[0] - start.at[0], at[1] - start.at[1]];
    if (effect === 'texture') {
      // It grows from the middle, so away from there is larger.
      const out = ([x, y]: Size) => Math.max(far(x - w / 2, y - h / 2), 40);
      editor.size = (start.size * out(at)) / out(start.at);
    } else if (effect === 'curve') {
      editor.curve = start.bend + (start.sideways ? dx / w : -dy / h) * 2;
    } else {
      editor.movePhoto(start.place, dx, dy, [w, h]);
    }
    changed();
  }

  function move() {
    const [a, b] = down.values();
    const { effect } = now();
    if (b && (effect === 'texture' || effect === 'photo')) pinch(a, b);
    else if (a) drag(a);
  }

  /** A pointer came or went, so what it changes begins again from here. */
  function again() {
    start = undefined;
    [origin = [0, 0]] = down.values();
  }

  const spot = (e: MouseEvent): Size => [e.clientX - box.x, e.clientY - box.y];

  surface.addEventListener('pointerdown', (e) => {
    if (e.button !== 0) return;
    surface.setPointerCapture(e.pointerId);
    if (!down.size) box = surface.getBoundingClientRect();
    down.set(e.pointerId, spot(e));
    again();
    if (now().effect === 'highlight') move();
  });
  surface.addEventListener('pointermove', (e) => {
    if (!down.has(e.pointerId)) return;
    down.set(e.pointerId, spot(e));
    move();
  });
  surface.addEventListener('lostpointercapture', (e) => {
    down.delete(e.pointerId);
    again();
  });

  // A wheel's small steps are added up, since a texture's size is kept in whole percents.
  let wheeled: { size: number; shown: number } | undefined;
  surface.addEventListener(
    'wheel',
    (e) => {
      const { editor, effect } = now();
      if (effect !== 'texture' && effect !== 'photo') return;
      e.preventDefault();
      if (down.size) return;
      const lines = e.deltaMode === WheelEvent.DOM_DELTA_LINE ? 16 : 1;
      // A trackpad's pinch comes as a wheel with Control, in smaller steps.
      const times = Math.exp(-e.deltaY * lines * (e.ctrlKey ? 0.01 : 0.0015));
      if (effect === 'texture') {
        const from = wheeled?.shown === editor.size ? wheeled.size : editor.size;
        editor.size = from * times;
        // Past an end it comes back at once.
        const past = Math.abs(from * times - editor.size) > 0.01;
        wheeled = { size: past ? editor.size : from * times, shown: editor.size };
      } else {
        box = surface.getBoundingClientRect();
        editor.pinchPhoto(editor.photoPlace, times, 0, spot(e), [box.width, box.height]);
      }
      changed();
    },
    { passive: false },
  );

  surface.addEventListener('keydown', (e) => {
    const { editor, effect } = now();
    const [x, y] = ARROWS[e.key] ?? [0, 0];
    const step = e.shiftKey ? 0.1 : 0.02;
    const times = { '+': 1.1, '=': 1.1, '-': 1 / 1.1 }[e.key];
    const by = { '[': -15, ']': 15 }[e.key];
    if (effect === 'highlight' && (x || y)) {
      const [across, down] = editor.lamp;
      editor.lamp = [across + x * step, down + y * step];
    } else if (effect === 'photo' && (x || y)) {
      const { clientWidth: w, clientHeight: h } = surface;
      editor.movePhoto(editor.photoPlace, x * step * w, y * step * h, [w, h]);
    } else if (effect === 'photo' && (times || by) && !e.metaKey && !e.ctrlKey) {
      const { clientWidth: w, clientHeight: h } = surface;
      editor.pinchPhoto(editor.photoPlace, times ?? 1, by ?? 0, [w / 2, h / 2], [w, h]);
    } else return;
    e.preventDefault();
    changed();
  });
}
