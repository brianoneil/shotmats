import english from "../locales/en.json";

/**
 * ShotMats marketing site Worker.
 * Redirects plain HTTP to HTTPS, then serves the static assets.
 */
export default {
  async fetch(request, env) {
    try {
      const url = new URL(request.url);
      if (!["127.0.0.1", "localhost", "[::1]"].includes(url.hostname) && isHttpRequest(request, url)) {
        url.protocol = "https:";
        return Response.redirect(url.toString(), 301);
      }

      if (url.pathname === "/api/invites") {
        return await requestInvite(request, env, url);
      }

      if (!env.ASSETS) {
        return new Response(english.common.error, { status: 500 });
      }

      if (url.pathname.endsWith(".mp4") && request.method === "GET") {
        return await serveFilm(request, env.ASSETS);
      }
      return env.ASSETS.fetch(request);
    } catch (error) {
      console.error(error);
      return new Response(english.common.error, { status: 500 });
    }
  },
};

// Some asset servers ignore the initial two-byte probe used by media players.
// Only slice the small hero film when the origin returns a full response.
async function serveFilm(request, assets) {
  const response = await assets.fetch(request);
  if (response.status !== 200 || !response.headers.get("Content-Type")?.startsWith("video/mp4")) {
    return response;
  }
  const headers = new Headers(response.headers);
  headers.set("Accept-Ranges", "bytes");
  const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get("Range") || "");
  const validator = request.headers.get("If-Range");
  if (!range || (!range[1] && !range[2]) || (validator && validator !== headers.get("ETag"))) {
    return new Response(response.body, { headers });
  }
  const file = await response.arrayBuffer();
  const size = file.byteLength;
  const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
  const end = range[1] && range[2] ? Math.min(size - 1, Number(range[2])) : size - 1;
  headers.delete("Content-Length");
  if (start > end) {
    headers.set("Content-Range", `bytes */${size}`);
    return new Response(null, { status: 416, headers });
  }
  headers.set("Content-Range", `bytes ${start}-${end}/${size}`);
  return new Response(file.slice(start, end + 1), { status: 206, headers });
}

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

async function requestInvite(request, env, url) {
  if (request.method !== "POST") return new Response(null, { status: 405, headers: { Allow: "POST" } });
  if (request.headers.get("Origin") !== url.origin ||
      request.headers.get("Content-Type") !== "application/json") {
    return new Response(null, { status: 403 });
  }
  const key = request.headers.get("CF-Connecting-IP") || "local";
  if (!(await env.INVITE_LIMIT.limit({ key })).success) return new Response(null, { status: 429 });
  if (!request.headers.has("Content-Length") || Number(request.headers.get("Content-Length")) > 2048) return new Response(null, { status: 413 });
  const data = await request.json().catch(() => null);
  const email = typeof data?.email === "string" ? data.email.trim().toLowerCase() : "";
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254 ||
      !["iPhone", "iPad", "Mac"].includes(data?.device)) {
    return new Response(null, { status: 400 });
  }

  // Keep review state private. A repeat submission never reopens an approved request.
  await env.INVITES.batch([
    env.INVITES.prepare(`CREATE TABLE IF NOT EXISTS requests (
      email TEXT NOT NULL, device TEXT NOT NULL, requested_at TEXT DEFAULT CURRENT_TIMESTAMP,
      reviewed_at TEXT, PRIMARY KEY (email, device)
    )`),
    env.INVITES.prepare("INSERT OR IGNORE INTO requests (email, device) VALUES (?, ?)").bind(email, data.device),
  ]);
  return new Response(null, { status: 204 });
}
