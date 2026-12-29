/** Sends www.wallpaper.fyi to wallpaper.fyi. Everything else is a file. */
interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> };
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.hostname === 'www.wallpaper.fyi') {
      url.hostname = 'wallpaper.fyi';
      return Response.redirect(url.href, 301);
    }
    const file = await env.ASSETS.fetch(request);
    if (file.status < 400) return file;
    // `_headers` has browsers keep whatever is under /assets/ for a year, a 404 too. While a deploy
    // spreads, a page can ask the other version for its script, and would stay broken.
    const missing = new Response(file.body, file);
    missing.headers.set('Cache-Control', 'no-store');
    return missing;
  },
};
