/**
 * MangaFlow — Vercel Serverless CORS + Referer Proxy (/api/proxy)
 *
 * 部署到 Vercel 時會與 web-reader/ 同網域自動啟用，前端會自動偵測
 * `/api/proxy?ping=1`，完全不需手動填寫代理網址！
 */

import { Readable } from "node:stream";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Accept",
  "Access-Control-Expose-Headers": "Content-Type, Content-Length, X-MangaFlow-Strategy",
};

const DEFAULT_UA =
  "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1";

export function isBlockedHostname(hostname) {
  const host = String(hostname || "").toLowerCase().replace(/^\[|\]$/g, "");
  if (
    !host ||
    host === "localhost" ||
    host === "0.0.0.0" ||
    host === "::1" ||
    host.endsWith(".local") ||
    host.endsWith(".internal") ||
    host.endsWith(".localhost")
  ) {
    return true;
  }
  const ipv4 = host.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
  if (ipv4) {
    const [a, b] = [Number(ipv4[1]), Number(ipv4[2])];
    if (a === 0 || a === 10 || a === 127) return true;
    if (a === 169 && b === 254) return true;
    if (a === 172 && b >= 16 && b <= 31) return true;
    if (a === 192 && b === 168) return true;
    if (a === 100 && b >= 64 && b <= 127) return true;
  }
  if (host.includes(":") && (host.startsWith("fc") || host.startsWith("fd") || host.startsWith("fe80"))) {
    return true;
  }
  return false;
}

function buildUpstreamHeaders(target, refererRaw, includeReferer) {
  const headers = {
    "User-Agent": DEFAULT_UA,
    "Accept-Language": "zh-TW,zh;q=0.9,ja;q=0.8,en;q=0.7",
  };
  if (includeReferer) {
    let ref = refererRaw && /^https?:\/\//i.test(refererRaw) ? refererRaw : target.origin + "/";
    try {
      const refUrl = new URL(ref);
      headers.Referer = refUrl.toString();
      headers.Origin = refUrl.origin;
    } catch {
      headers.Referer = target.origin + "/";
      headers.Origin = target.origin;
    }
  }
  return headers;
}

function setCors(res) {
  for (const [k, v] of Object.entries(CORS_HEADERS)) {
    res.setHeader(k, v);
  }
}

export default async function handler(req, res) {
  setCors(res);

  if (req.method === "OPTIONS") {
    res.status(204).end();
    return;
  }
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.status(405).json({ ok: false, error: "Method not allowed" });
    return;
  }

  const host = req.headers.host || "localhost";
  const reqUrl = new URL(req.url || "/", `https://${host}`);

  if (reqUrl.searchParams.get("ping") === "1") {
    res.setHeader("Cache-Control", "no-store");
    res.status(200).json({ ok: true, proxy: "mangaflow", runtime: "vercel" });
    return;
  }

  const targetRaw = reqUrl.searchParams.get("url") || "";
  const refererRaw = reqUrl.searchParams.get("referer") || "";
  if (!targetRaw) {
    res.status(400).json({ ok: false, error: "Missing ?url= parameter" });
    return;
  }

  let target;
  try {
    target = new URL(targetRaw);
  } catch {
    res.status(400).json({ ok: false, error: "Invalid target URL" });
    return;
  }

  if (target.protocol !== "http:" && target.protocol !== "https:") {
    res.status(400).json({ ok: false, error: "Only http/https URLs are allowed" });
    return;
  }
  if (isBlockedHostname(target.hostname)) {
    res.status(403).json({ ok: false, error: "Target host is blocked" });
    return;
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 15000);

  try {
    let strategy = "with-referer";
    let upstream = await fetch(target.toString(), {
      method: req.method,
      headers: buildUpstreamHeaders(target, refererRaw, true),
      redirect: "follow",
      signal: controller.signal,
    });

    if (upstream.status === 403 || upstream.status === 401) {
      const retry = await fetch(target.toString(), {
        method: req.method,
        headers: buildUpstreamHeaders(target, "", false),
        redirect: "follow",
        signal: controller.signal,
      });
      if (retry.ok) {
        upstream = retry;
        strategy = "no-referer-fallback";
      }
    }

    const contentType = upstream.headers.get("content-type");
    if (contentType) res.setHeader("Content-Type", contentType);
    res.setHeader("X-MangaFlow-Strategy", strategy);

    if (upstream.ok && contentType && contentType.toLowerCase().startsWith("image/")) {
      res.setHeader("Cache-Control", "public, max-age=3600");
    }

    res.status(upstream.status);
    if (req.method === "HEAD" || !upstream.body) {
      res.end();
      return;
    }
    Readable.fromWeb(upstream.body).pipe(res);
  } catch (err) {
    res.status(502).json({
      ok: false,
      error: err?.name === "AbortError" ? "Upstream timeout" : String(err?.message || err),
    });
  } finally {
    clearTimeout(timer);
  }
}
