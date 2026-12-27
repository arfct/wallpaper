/** Sends www.wallpaper.fyi to wallpaper.fyi. Everything else is a file. */
interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> };
}

export default {
  fetch(request: Request, env: Env): Response | Promise<Response> {
    const url = new URL(request.url);
    if (url.hostname !== 'www.wallpaper.fyi') return env.ASSETS.fetch(request);
    url.hostname = 'wallpaper.fyi';
    return Response.redirect(url.href, 301);
  },
};
