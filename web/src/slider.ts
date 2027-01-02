/** A slider that a pointer moves with stops to catch it, and a keyboard by whole percents. */
import { clamp } from './core/color';

export interface Range {
  min: number;
  max: number;
  stops: readonly number[];
}

const PART = { min: 0, max: 1, stops: [0, 0.25, 0.5, 0.75, 1] };
export const RANGES = {
  strength: PART,
  depth: PART,
  highlight: PART,
  size: { min: 0.5, max: 2, stops: [0.5, 1, 1.5, 2] },
  blur: { min: 0, max: 2, stops: [0, 0.5, 1, 1.5, 2] },
  curve: { min: -1, max: 1, stops: [-1, -0.5, 0, 0.5, 1] },
} as const satisfies Record<string, Range>;

/** How near a stop catches the thumb, as a share of the slider's length. */
const CATCH = 0.03;

/** `value` as a whole percentage. */
export const whole = (value: number): number => Math.round(value * 100) / 100 + 0;

/** Where a thumb let go at `value` stays. */
export function snap(value: number, { min, max, stops }: Range): number {
  const near = stops.find((stop) => Math.abs(stop - value) <= CATCH * (max - min) + 1e-9);
  return near ?? whole(clamp(value, min, max));
}

export const percent = (value: number): string => `${Math.round(value * 100)}%`.replace('-', '−');

/** A curve's amount in words. */
export const bent = (value: number): string =>
  `${percent(Math.abs(value))} ${Math.round(value * 100) < 0 ? 'concave' : 'convex'}`;

const THUMB = 28;

export class Slider {
  private input: HTMLInputElement;
  private label: Element;
  private value = Number.NaN;

  /** `set` is given each value a person moves it to. `says` is its value in words. */
  constructor(
    private root: HTMLElement,
    private range: Range,
    private set: (value: number) => void,
    private says = percent,
  ) {
    this.input = root.querySelector('input') as HTMLInputElement;
    this.label = root.nextElementSibling as Element;
    const { min, max, stops } = range;
    const marks = stops
      .map((stop) => `<b style="left: ${((stop - min) / (max - min)) * 100}%"></b>`)
      .join('');
    root.insertAdjacentHTML(
      'beforeend',
      `<span class="track"><i></i></span><span class="run">${marks}<i></i></span>`,
    );
    this.input.addEventListener('input', () => set(whole(this.input.valueAsNumber)));
    this.follow();
  }

  disable(off: boolean) {
    this.input.disabled = off;
  }

  show(value: number) {
    if (value === this.value) return;
    this.value = value;
    const { min, max } = this.range;
    this.root.style.setProperty('--at', String((value - min) / (max - min)));
    this.input.valueAsNumber = value;
    this.input.setAttribute('aria-valuetext', this.says(value));
    this.label.textContent = percent(value);
  }

  private follow() {
    const { root, range, input } = this;
    const { min, max } = range;
    let left = 0;
    let length = 1;
    /** How far from the thumb's middle it was taken hold of. */
    let off = 0;
    let last = Number.NaN;
    const move = (e: PointerEvent) => {
      const next = snap(min + ((e.clientX - off - left) / length) * (max - min), range);
      if (next === last) return;
      last = next;
      // A tick, on phones that have one for pages.
      if (e.pointerType === 'touch' && range.stops.includes(next)) navigator.vibrate?.(8);
      this.set(next);
    };
    root.addEventListener('pointerdown', (e) => {
      if (e.button !== 0 || !e.isPrimary || input.disabled) return;
      // Keeps the focus from leaving the input, which a press on what is around it would do.
      e.preventDefault();
      input.focus({ preventScroll: true, focusVisible: false } as FocusOptions);
      root.setPointerCapture(e.pointerId);
      const box = root.getBoundingClientRect();
      left = box.x + THUMB / 2;
      length = Math.max(box.width - THUMB, 1);
      last = this.value;
      off = e.clientX - (left + ((this.value - min) / (max - min)) * length);
      if (Math.abs(off) <= THUMB / 2 + 4) return;
      off = 0;
      move(e);
    });
    root.addEventListener('mousedown', (e) => e.preventDefault());
    root.addEventListener('pointermove', (e) => {
      if (root.hasPointerCapture(e.pointerId)) move(e);
    });
  }
}
