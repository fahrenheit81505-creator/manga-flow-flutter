/**
 * MangaFlow — Cloudflare Worker CORS + Referer Proxy
 *
 * 部署方式（二選一）：
 * A. 網頁控制台：https://dash.cloudflare.com/ → Workers & Pages → Create Worker
 *    貼上本檔案程式碼 → Deploy
 * B. CLI：於本專案 web-reader/ 目錄執行 `npx wrangler deploy`
 *
 * 完成後在「漫流 MangaFlow」網頁版的「代理連線設定」填入：
 *   https://你的子網域.workers.dev/?url={url}&referer={referer}
 */

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Accept",
  "Access-Control-Expose-Headers": "Content-Type, Content-Length, X-MangaFlow-Strategy",
};

const DEFAULT_UA =
  "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1";

function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

function isBlockedHostname(hostname) {
  const host = hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (
    host === "localhost" ||
    host === "0.0.0.0" ||
    host === "::1" ||
    host.endsWith(".local") ||
    host.endsWith(".internal") ||
    host.endsWith(".localhost")
  ) {
    return true;
  }
  // IPv4 private / loopback / link-local ranges
  const ipv4 = host.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
  if (ipv4) {
    const [a, b] = [Number(ipv4[1]), Number(ipv4[2])];
    if (a === 0 || a === 10 || a === 127) return true;
    if (a === 169 && b === 254) return true;
    if (a === 172 && b >= 16 && b <= 31) return true;
    if (a === 192 && b === 168) return true;
    if (a === 100 && b >= 64 && b <= 127) return true;
  }
  // IPv6 loopback / unique local / link-local
  if (host.includes(":") && (host.startsWith("fc") || host.startsWith("fd") || host.startsWith("fe80"))) {
    return true;
  }
  return false;
}

function buildUpstreamHeaders(target, refererRaw, includeReferer) {
  const headers = new Headers({
    "User-Agent": DEFAULT_UA,
    "Accept-Language": "zh-TW,zh;q=0.9,ja;q=0.8,en;q=0.7",
  });
  if (includeReferer) {
    let ref = refererRaw;
    if (!ref || !/^https?:\/\//i.test(ref)) {
      ref = target.origin + "/";
    }
    try {
      const refUrl = new URL(ref);
      headers.set("Referer", refUrl.toString());
      headers.set("Origin", refUrl.origin);
    } catch {
      headers.set("Referer", target.origin + "/");
      headers.set("Origin", target.origin);
    }
  }
  return headers;
}

export default {
  async fetch(request) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    if (request.method !== "GET" && request.method !== "HEAD") {
      return jsonResponse({ ok: false, error: "Method not allowed" }, 405);
    }

    const incomingUrl = new URL(request.url);
    if (incomingUrl.searchParams.get("ping") === "1") {
      return jsonResponse({
        ok: true,
        proxy: "mangaflow",
        runtime: "cloudflare-worker",
      });
    }

    const targetRaw = incomingUrl.searchParams.get("url");
    const refererRaw = incomingUrl.searchParams.get("referer") || "";
    if (!targetRaw) {
      return jsonResponse({ ok: false, error: "Missing ?url= parameter" }, 400);
    }

    let target;
    try {
      target = new URL(targetRaw);
    } catch {
      return jsonResponse({ ok: false, error: "Invalid target URL" }, 400);
    }

    if (target.protocol !== "http:" && target.protocol !== "https:") {
      return jsonResponse({ ok: false, error: "Only http/https URLs are allowed" }, 400);
    }
    if (isBlockedHostname(target.hostname)) {
      return jsonResponse({ ok: false, error: "Target host is blocked" }, 403);
    }

    let strategy = "with-referer";
    let upstream = await fetch(target.toString(), {
      method: request.method,
      headers: buildUpstreamHeaders(target, refererRaw, true),
      redirect: "follow",
    });

    if (upstream.status === 403 || upstream.status === 401) {
      const retry = await fetch(target.toString(), {
        method: request.method,
        headers: buildUpstreamHeaders(target, "", false),
        redirect: "follow",
      });
      if (retry.ok) {
        upstream = retry;
        strategy = "no-referer-fallback";
      }
    }

    const responseHeaders = new Headers(upstream.headers);
    for (const [k, v] of Object.entries(CORS_HEADERS)) {
      responseHeaders.set(k, v);
    }
    responseHeaders.set("X-MangaFlow-Strategy", strategy);
    responseHeaders.delete("Content-Security-Policy");
    responseHeaders.delete("Content-Security-Policy-Report-Only");
    responseHeaders.delete("X-Frame-Options");
    responseHeaders.delete("Set-Cookie");

    const ctype = (responseHeaders.get("Content-Type") || "").toLowerCase();
    if (upstream.ok && ctype.startsWith("image/")) {
      responseHeaders.set("Cache-Control", "public, max-age=3600");
    }

    return new Response(upstream.body, {
      status: upstream.status,
      headers: responseHeaders,
    });
  },
};
