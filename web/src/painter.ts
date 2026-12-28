/**
 * Draws what the page shows: the wallpaper, and the color picker's field. It runs
 * in a worker of its own (`painter.worker.ts`), so that no drawing holds up a
 * drag, and on the page where a worker can't have a canvas.
 */
import { field, type Spec } from './core/color';
import type { PhotoPlace } from './core/place';
import { put } from './pixels';
import { type Photo, photoFrom, Renderer } from './renderer';

/** What to show, all of it, so that a newer one can take the place of one not drawn yet. */
export interface Picture {
  spec: Spec;
  /** The `id` a photo was loaded with. */
  photo?: number;
  place: PhotoPlace;
  /** In pixels. */
  w: number;
  h: number;
  /** The field's. */
  hue: number;
}

export type Ask = { picture: Picture } | { id: number; file: Blob };
export type Reply =
  /** The worker's first: whether it can draw. */
  | { able: boolean }
  /** This browser can't draw the wallpaper. */
  | { broken: true }
  /** A photo's size, or none if it can't be read. */
  | { id: number; w?: number; h?: number };

type Canvas = HTMLCanvasElement | OffscreenCanvas;

export class Painter {
  private renderer?: Renderer;
  private photos = new Map<number, Photo>();
  private next?: Picture;
  private asked = false;
  private shown?: number;
  private hue = Number.NaN;

  constructor(
    canvas: Canvas,
    private field: Canvas,
    private reply: (reply: Reply) => void,
  ) {
    try {
      this.renderer = new Renderer(canvas, () => this.ask());
    } catch (error) {
      console.error(error);
      reply({ broken: true });
    }
  }

  take(ask: Ask) {
    if ('picture' in ask) {
      this.next = ask.picture;
      this.ask();
    } else this.load(ask.id, ask.file);
  }

  /** Draws the latest once, however many come before the next frame. */
  private ask() {
    if (this.asked) return;
    this.asked = true;
    requestAnimationFrame(() => {
      this.asked = false;
      this.draw();
    });
  }

  private draw() {
    if (!this.next) return;
    const { spec, photo, place, w, h, hue } = this.next;
    if (photo !== this.shown) {
      // Lets go of the one before it, and of any that were never shown.
      const past = photo ?? (this.shown ?? -1) + 1;
      for (const id of this.photos.keys()) if (id < past) this.photos.delete(id);
      this.shown = photo;
    }
    this.renderer?.draw(
      spec,
      photo === undefined ? undefined : this.photos.get(photo),
      w,
      h,
      place,
    );
    if (hue !== this.hue) {
      this.hue = hue;
      put(this.field, field(hue, this.field.width, this.field.height));
    }
  }

  private async load(id: number, file: Blob) {
    try {
      const bitmap = await createImageBitmap(file);
      const { width: w, height: h } = bitmap;
      this.photos.set(id, await photoFrom(bitmap));
      bitmap.close();
      this.reply({ id, w, h });
    } catch (error) {
      console.error(error);
      this.reply({ id });
    }
  }
}
