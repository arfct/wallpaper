/** The page's side of the painter: tells it what to show, and never waits for it. */
import type { Ask, Picture, Reply } from './painter';

/** A photo as it was chosen, and its size. `id` is what the painter knows it by. */
export interface Photo {
  id: number;
  file: Blob;
  w: number;
  h: number;
  /** Its address, if it came from the web. A link can have only that. */
  source?: string;
}

export class Drawing {
  private send?: (ask: Ask) => void;
  private picture?: Picture;
  private photos = 0;
  private loading = new Map<number, (size: { w?: number; h?: number }) => void>();
  private ready: () => void = () => {};
  private started = new Promise<void>((done) => {
    this.ready = done;
  });

  /** `broken` is called if this browser can't draw the wallpaper. */
  constructor(
    private canvas: HTMLCanvasElement,
    private field: HTMLCanvasElement,
    private broken: () => void,
  ) {
    const worker = new Worker(new URL('./painter.worker.ts', import.meta.url), { type: 'module' });
    worker.onmessage = ({ data }: MessageEvent<Reply>) => {
      if (!('able' in data)) this.hear(data);
      else if (data.able) {
        const canvases = [canvas, field].map((c) => c.transferControlToOffscreen());
        worker.postMessage({ canvas: canvases[0], field: canvases[1] }, canvases);
        this.begin((ask) => worker.postMessage(ask));
      } else {
        worker.terminate();
        this.here();
      }
    };
    worker.onerror = (e) => {
      console.error(e.message);
      if (!this.send) this.here();
    };
  }

  /** Draws on the page's own thread. */
  private async here() {
    const { Painter } = await import('./painter');
    const painter = new Painter(this.canvas, this.field, (reply) => this.hear(reply));
    this.begin((ask) => painter.take(ask));
  }

  private begin(send: (ask: Ask) => void) {
    this.send = send;
    this.ready();
    if (this.picture) send({ picture: this.picture });
  }

  private hear(reply: Reply) {
    if ('broken' in reply) this.broken();
    else if ('id' in reply) {
      this.loading.get(reply.id)?.(reply);
      this.loading.delete(reply.id);
    }
  }

  show(picture: Picture) {
    this.picture = picture;
    this.send?.({ picture });
  }

  /** Has the painter read a photo, ready to be shown. */
  async load(chosen: Blob): Promise<Photo> {
    // A copy, since the file can be changed or taken away before the download reads it.
    const file = new Blob([await chosen.arrayBuffer()], { type: chosen.type });
    await this.started;
    const id = this.photos++;
    const { w, h } = await new Promise<{ w?: number; h?: number }>((done) => {
      this.loading.set(id, done);
      this.send?.({ id, file });
    });
    if (!w || !h) throw new Error('not a picture');
    return { id, file, w, h };
  }
}
