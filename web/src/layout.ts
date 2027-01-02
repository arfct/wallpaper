/**
 * Where the editor's parts are in a window, after the Apple app's
 * `EditorLayout.swift`. On a phone the preview is at the left and the controls
 * run from its left edge to the buttons' right; on a wider window both are
 * centered. A short, wide window has the controls beside the preview, where the
 * Apple app has none.
 */
import type { Size } from './core/place';

export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface Insets {
  top: number;
  right: number;
  bottom: number;
  left: number;
}

export interface Layout {
  preview: Rect;
  /** The column beside the preview: its corner, how wide a button is, and what is between two. */
  buttons: { x: number; y: number; size: number; gap: number };
  controls: Rect;
  /** Under the controls, on a full preview. */
  sheet: Rect;
  /** Where the end colors' dots are down the preview, to their centers. */
  dots: { top: number; bottom: number };
  /** Where the middle color's dot goes. On a full preview it stays between the others, clear of the controls. */
  middles: [low: number, high: number];
  /** The picker's size, and the lowest it goes down the preview. */
  picker: { w: number; h: number; foot: number };
}

const BUTTON = 48;
/** How many buttons are beside the preview, and the sizes and gaps they can have. */
const COUNT = 7;
const BUTTONS = [
  [BUTTON, 12],
  [44, 8],
  [40, 8],
  [36, 8],
] as const;
/** How far the sheet is from the window's edges on a phone, and the controls from the sheet's. */
const MARGIN = 12;
const PICKER = 216;
/** How far in the picker is, past the dots. */
export const PICKER_X = 58;

/** The height of the controls with `rows` sliders over the effects. */
const height = (rows: number) => rows * 44 + 12 + 1 + 12 + 60;

/** `shape` is the picture's. `full` has the preview fill the window, under the other parts. */
export function layout(
  [w, h]: Size,
  insets: Insets,
  shape: Size,
  rows: number,
  full: boolean,
): Layout {
  const wide = w >= 600;
  const beside = !full && h < 540 && w >= 540 && w > h;
  const small = w < 360;
  const side = (small ? 16 : 24) + insets.left;
  const edge = (small ? 16 : 24) + insets.right;
  const tall = height(rows);
  const top = Math.max(insets.top + 2, h < 540 ? 16 : wide ? 32 : 24);
  const low = Math.max(insets.bottom, full ? (small ? 8 : MARGIN) + 16 : beside ? 16 : 28);
  const foot = h - tall - low;
  const pad = small ? 12 : 20;
  const inner = small ? 8 + pad : MARGIN + pad;

  // Smaller in a short window, so that all of them fit.
  const column = beside ? h - top : foot - top - (full ? 16 : 0);
  const [size, gap] =
    BUTTONS.find(([size, gap]) => COUNT * size + (COUNT - 1) * gap <= column) ??
    BUTTONS[BUTTONS.length - 1];

  let room: Size;
  // The least the controls need beside the preview, and more in a wider window.
  const least = Math.min(Math.max(w * 0.36, 300), 440);
  if (full) room = [w, h];
  else if (beside) room = [w - side - edge - BUTTON - least - 40, h - top - low];
  else if (wide) room = [w - 2 * (Math.max(side, edge) + BUTTON + 20), foot - 20 - top];
  else room = [w - side - edge - BUTTON - 16, foot - 20 - top];
  const scale = Math.max(Math.min(room[0] / shape[0], room[1] / shape[1]), 40 / shape[1]);
  const [pw, ph] = full ? [w, h] : [shape[0] * scale, shape[1] * scale];

  let controls: Rect;
  let x = 0;
  let y = 0;
  let right = w - edge - BUTTON;
  if (beside) {
    const across = Math.min(440, w - side - edge - pw - BUTTON - 40);
    // The three are centered together.
    x = Math.max((w - pw - 20 - across - 20 - BUTTON) / 2, side);
    y = top + (room[1] - ph) / 2;
    controls = { x: x + pw + 20, y: foot, w: across, h: tall };
    right = controls.x + across + 20;
  } else {
    const across = wide
      ? Math.min(440, w - 2 * Math.max(side, edge))
      : w - (full ? 2 * inner : side + edge);
    controls = { x: wide ? (w - across) / 2 : full ? inner : side, y: foot, w: across, h: tall };
    if (!full) {
      x = wide ? (w - pw) / 2 : side;
      // One on its side over an upright window is halfway down the room for it.
      y = top + (shape[0] > shape[1] && w < h ? (room[1] - ph) / 2 : 0);
      if (wide) right = Math.min(right, x + pw + 20);
    }
  }

  const inset = Math.min(ph < 300 ? 24 : 44, ph / 4);
  // The controls of a wide window are clear of the dots.
  const dots = full
    ? { top: top + 20, bottom: wide ? h - 44 : foot - 48 }
    : { top: inset, bottom: ph - inset };
  // Beside the preview, the controls are under what of the picker is past it.
  const most = beside ? Math.min(ph, foot - 12 - y) : full ? foot - 28 : ph;
  return {
    preview: { x, y, w: pw, h: ph },
    buttons: { x: right + BUTTON - size, y: top, size, gap },
    controls,
    sheet: { x: controls.x - pad, y: foot - 16, w: controls.w + 2 * pad, h: tall + 32 },
    dots,
    middles: full ? [dots.top, dots.bottom] : [0, ph],
    picker: {
      w: Math.min(PICKER, right - 12 - x - PICKER_X),
      h: Math.min(PICKER, Math.max(most - 12, 100)),
      foot: Math.max(most, 0),
    },
  };
}

/** How far down the preview the picker is, for a dot `dot` down it. */
export const pickerTop = ({ picker: { h, foot } }: Layout, dot: number): number =>
  Math.min(Math.max(dot - h / 2, 30), Math.max(foot - h, 0));
