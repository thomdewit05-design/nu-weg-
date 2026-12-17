// Nu Weg routeproxy (Cloudflare Worker).
//
// De app praat alleen met deze worker. De sleutel van Stadia Maps staat hier als geheim
// (STADIA_API_KEY) en komt nooit in de app of in de repository.
//
//   POST /route             -> Valhalla route
//   POST /trace_attributes  -> Valhalla trace_attributes (soort pad langs de route)
//   GET  /config.json       -> instellingenbestand van de app (src/config.js)
//   GET  /style.json        -> kaartstijl licht
//   GET  /style-dark.json   -> kaartstijl donker
//   GET  /m/...             -> tegels, lettertypen en iconen van de kaart

import appConfig from "./config.js";

const API = "https://api.stadiamaps.com";
const TILES = "https://tiles.stadiamaps.com";
const ALLOWED_COSTINGS = new Set(["bicycle", "motor_scooter", "low_speed_vehicle", "auto", "pedestrian"]);
const MAX_BODY_BYTES = 200_000;

// Geheugen per worker-instantie: een eenvoudige rem per IP-adres. Niet waterdicht (elke
// instantie telt apart), de harde grens is de dagteller in KV hieronder.
const perMinute = new Map();

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (request.method === "GET" && url.pathname === "/config.json") {
        return json(appConfig, 200, { "Cache-Control": "public, max-age=300" });
      }
      if (request.method === "GET" && url.pathname === "/style.json") {
        return mapAsset(`/styles/${env.STYLE_LIGHT || "alidade_smooth"}.json`, url, env);
      }
      if (request.method === "GET" && url.pathname === "/style-dark.json") {
        return mapAsset(`/styles/${env.STYLE_DARK || "alidade_smooth_dark"}.json`, url, env);
      }
      if (request.method === "GET" && url.pathname.startsWith("/m/")) {
        return mapAsset(decodeURI(url.pathname.slice(2)) + url.search, url, env);
      }
      if (request.method === "POST" && (url.pathname === "/route" || url.pathname === "/trace_attributes")) {
        return routing(request, url.pathname, env);
      }
      return json({ error: "not_found" }, 404);
    } catch (error) {
      return json({ error: "proxy_error" }, 502);
    }
  },
};

async function routing(request, path, env) {
  if (!env.STADIA_API_KEY) return json({ error: "not_configured" }, 503);
  if (request.headers.get("X-NuWeg-Client") !== (env.CLIENT_ID || "nuweg-ios")) {
    return json({ error: "forbidden" }, 403);
  }
  if (appConfig.navigationEnabled === false) return json({ error: "navigation_disabled" }, 402);

  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  if (!allowPerMinute(ip, Number(env.PER_IP_PER_MINUTE || 20))) {
    return json({ error: "rate_limited" }, 429);
  }

  const text = await request.text();
  if (text.length > MAX_BODY_BYTES) return json({ error: "too_large" }, 400);
  let body;
  try {
    body = JSON.parse(text);
  } catch {
    return json({ error: "bad_json" }, 400);
  }
  if (!body || typeof body !== "object" || !ALLOWED_COSTINGS.has(body.costing)) {
    return json({ error: "bad_request" }, 400);
  }
  if (path === "/route" && !(Array.isArray(body.locations) && body.locations.length >= 2 && body.locations.length <= 5)) {
    return json({ error: "bad_request" }, 400);
  }

  // Dagteller over alle gebruikers samen: beschermt het tegoed bij de routedienst.
  if (path === "/route" && !(await withinDailyLimit(env))) {
    return json({ error: "daily_limit" }, 429);
  }

  const upstream = await fetch(`${API}${path}/v1?api_key=${encodeURIComponent(env.STADIA_API_KEY)}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  // Tegoed op of sleutel geweigerd: de app valt terug op Apple Kaarten.
  if ([401, 402, 403, 429].includes(upstream.status)) return json({ error: "credit_exhausted" }, 402);
  return new Response(upstream.body, {
    status: upstream.status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

async function mapAsset(pathAndQuery, url, env) {
  if (!env.STADIA_API_KEY) return json({ error: "not_configured" }, 503);
  const target = new URL(TILES + pathAndQuery);
  if (target.origin !== TILES) return json({ error: "bad_request" }, 400);
  target.searchParams.set("api_key", env.STADIA_API_KEY);
  const upstream = await fetch(target.toString(), { cf: { cacheEverything: true, cacheTtl: 86400 } });
  const type = upstream.headers.get("Content-Type") || "application/octet-stream";
  const headers = { "Content-Type": type, "Cache-Control": "public, max-age=86400" };
  if (!upstream.ok) return new Response(null, { status: upstream.status === 404 ? 404 : 502 });
  if (type.includes("json")) {
    // Stijl en bronbeschrijving verwijzen naar de kaartdienst; laat alles via deze worker lopen,
    // zodat de sleutel nooit bij de app komt.
    let text = await upstream.text();
    text = text.split(TILES + "/").join(`${url.origin}/m/`);
    text = text.replace(/([?&])api_key=[^"&]*&?/g, "$1").replace(/[?&]"/g, '"');
    return new Response(text, { status: 200, headers });
  }
  return new Response(upstream.body, { status: 200, headers });
}

function allowPerMinute(ip, limit) {
  const minute = Math.floor(Date.now() / 60000);
  const entry = perMinute.get(ip);
  if (!entry || entry.minute !== minute) {
    if (perMinute.size > 5000) perMinute.clear();
    perMinute.set(ip, { minute, count: 1 });
    return true;
  }
  entry.count += 1;
  return entry.count <= limit;
}

async function withinDailyLimit(env) {
  const limit = Number(env.DAILY_ROUTE_LIMIT || 0);
  if (!limit || !env.COUNTERS) return true; // geen grens ingesteld
  const key = "routes:" + new Date().toISOString().slice(0, 10);
  const count = Number((await env.COUNTERS.get(key)) || 0);
  if (count >= limit) return false;
  await env.COUNTERS.put(key, String(count + 1), { expirationTtl: 172800 });
  return true;
}

function json(value, status = 200, extra = {}) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { "Content-Type": "application/json", ...extra },
  });
}
