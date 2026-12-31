/**
 * MangaFlow — Cloudflare Worker CORS + Referer Proxy Template
 *
 * 部署方式：
 * 1. 前往 https://dash.cloudflare.com/ → Workers & Pages → Create Worker
 * 2. 將本檔案程式碼完整貼上並點選 Deploy
 * 3. 在「漫流 MangaFlow」網頁版的「設定 → 代理 URL 範本」填入：
 *    https://你的子網域.workers.dev/?url={url}&referer={referer}
 */

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

export default {
  async fetch(request) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const incomingUrl = new URL(request.url);
    const targetRaw = incomingUrl.searchParams.get("url");
    const refererRaw = incomingUrl.searchParams.get("referer") || "";

    if (!targetRaw) {
      return new Response(
        JSON.stringify({ ok: false, error: "Missing ?url= parameter" }),
        {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        }
      );
    }

    let target;
    try {
      target = new URL(targetRaw);
    } catch {
      return new Response("Invalid target URL", { status: 400, headers: CORS_HEADERS });
    }

    if (target.protocol !== "http:" && target.protocol !== "https:") {
      return new Response("Only http/https URLs are allowed", {
        status: 400,
        headers: CORS_HEADERS,
      });
    }

    const upstreamHeaders = new Headers({
      "User-Agent":
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
      "Accept-Language": "zh-TW,zh;q=0.9,ja;q=0.8,en;q=0.7",
    });

    if (refererRaw && /^https?:\/\//i.test(refererRaw)) {
      upstreamHeaders.set("Referer", refererRaw);
      try {
        upstreamHeaders.set("Origin", new URL(refererRaw).origin);
      } catch {
        // Ignore invalid origin
      }
    }

    const upstream = await fetch(target.toString(), {
      method: request.method === "HEAD" ? "HEAD" : "GET",
      headers: upstreamHeaders,
      redirect: "follow",
    });

    const responseHeaders = new Headers(upstream.headers);
    for (const [k, v] of Object.entries(CORS_HEADERS)) {
      responseHeaders.set(k, v);
    }
    responseHeaders.delete("Content-Security-Policy");
    responseHeaders.delete("X-Frame-Options");

    return new Response(upstream.body, {
      status: upstream.status,
      headers: responseHeaders,
    });
  },
};
