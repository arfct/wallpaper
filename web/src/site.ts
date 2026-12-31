/** Sends www.wallpaper.fyi to wallpaper.fyi, tells Apple which App Clip opens its links, and answers /edit with the page, which opens its editor there. Everything else is a file. */
interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> };
}

/** Apple takes this only as JSON, and not through a redirect. */
const ASSOCIATION = { appclips: { apps: ['TVA9Z8LD95.com.artifact.wallpaper.clip'] } };

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.hostname === 'www.wallpaper.fyi') {
      url.hostname = 'wallpaper.fyi';
      return Response.redirect(url.href, 301);
    }
    if (url.pathname === '/.well-known/apple-app-site-association')
      return Response.json(ASSOCIATION);
    // The page's own addresses are relative, so a slash after it would lose them.
    if (url.pathname === '/edit/') {
      url.pathname = '/edit';
      return Response.redirect(url.href, 301);
    }
    const page = url.pathname === '/edit';
    if (page) url.pathname = '/';
    const file = await env.ASSETS.fetch(page ? new Request(url, request) : request);
    if (file.status < 400) return file;
    // `_headers` has browsers keep whatever is under /assets/ for a year, a 404 too. While a deploy
    // spreads, a page can ask the other version for its script, and would stay broken.
    const missing = new Response(file.body, file);
    missing.headers.set('Cache-Control', 'no-store');
    return missing;
  },
};
