/**
 * ShotMats marketing site Worker.
 * Redirects plain HTTP to HTTPS, then serves the static assets.
 */
export default {
  async fetch(request, env) {
    try {
      const url = new URL(request.url);
      if (isHttpRequest(request, url)) {
        url.protocol = "https:";
        return Response.redirect(url.toString(), 301);
      }

      if (!env.ASSETS) {
        return new Response("Static assets binding is unavailable.", { status: 500 });
      }

      return env.ASSETS.fetch(request);
    } catch (error) {
      const message = error instanceof Error ? error.message : "Unexpected Worker error";
      return new Response(message, { status: 500 });
    }
  },
};

/** Cloudflare may present the Worker URL as HTTPS even when the visitor used HTTP. */
function isHttpRequest(request, url) {
  if (url.protocol === "http:") {
    return true;
  }

  const visitor = request.headers.get("CF-Visitor");
  if (!visitor) {
    return false;
  }

  try {
    return JSON.parse(visitor).scheme === "http";
  } catch {
    return false;
  }
}
