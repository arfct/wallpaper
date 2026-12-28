/** The painter, off the page's thread. The page gives it the canvases once it says it can draw. */
import { type Ask, Painter, type Reply } from './painter';

const reply = (reply: Reply) => postMessage(reply);

/** Safari before 17 has no WebGL in a worker. */
function able(): boolean {
  const gl = new OffscreenCanvas(1, 1).getContext('webgl2');
  gl?.getExtension('WEBGL_lose_context')?.loseContext();
  return Boolean(gl);
}

let painter: Painter | undefined;

addEventListener(
  'message',
  ({ data }: MessageEvent<Ask | { canvas: OffscreenCanvas; field: OffscreenCanvas }>) => {
    if ('canvas' in data) painter = new Painter(data.canvas, data.field, reply);
    else painter?.take(data);
  },
);

reply({ able: able() });
