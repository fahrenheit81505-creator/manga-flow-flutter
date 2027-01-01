#!/usr/bin/env node
/**
 * MangaFlow — 零相依性本機 Node.js 代理伺服器（同時提供網頁版與 /api/proxy）
 *
 * 使用方式（需要 Node.js 18+）：
 *   node local-proxy.mjs
 *
 * 啟動後打開 http://127.0.0.1:8787 即可直接跨網域抓取漫畫網頁與圖片，
 * 前端會自動偵測同網域的 /api/proxy，完全免設定 CORS！
 */

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { Readable } from "node:stream";
import { fileURLToPath } from "node:url";

const PORT = Number(process.env.PORT || 8787);
const HOST = process.env.HOST || "127.0.0.1";
const ROOT_DIR = path.dirname(fileURLToPath(import.meta.url));

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".webmanifest": "application/manifest+json; charset=utf-8",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".png": "image/png",
  ".webp": "image/webp",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
};

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Accept",
  "Access-Control-Expose-Headers": "Content-Type, Content-Length, X-MangaFlow-Strategy",
};

const DEFAULT_UA =
  "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1";

function isBlockedHostname(hostname) {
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
    const ref = refererRaw && /^https?:\/\//i.test(refererRaw) ? refererRaw : target.origin + "/";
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

function sendJson(res, status, data) {
  res.writeHead(status, {
    ...CORS_HEADERS,
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
  });
  res.end(JSON.stringify(data));
}

async function handleProxy(req, res, reqUrl) {
  if (req.method === "OPTIONS") {
    res.writeHead(204, CORS_HEADERS);
    res.end();
    return;
  }
  if (req.method !== "GET" && req.method !== "HEAD") {
    sendJson(res, 405, { ok: false, error: "Method not allowed" });
    return;
  }

  if (reqUrl.searchParams.get("ping") === "1") {
    sendJson(res, 200, { ok: true, proxy: "mangaflow", runtime: "local-node" });
    return;
  }

  const targetRaw = reqUrl.searchParams.get("url") || "";
  const refererRaw = reqUrl.searchParams.get("referer") || "";
  if (!targetRaw) {
    sendJson(res, 400, { ok: false, error: "Missing ?url= parameter" });
    return;
  }

  let target;
  try {
    target = new URL(targetRaw);
  } catch {
    sendJson(res, 400, { ok: false, error: "Invalid target URL" });
    return;
  }
  if (target.protocol !== "http:" && target.protocol !== "https:") {
    sendJson(res, 400, { ok: false, error: "Only http/https URLs are allowed" });
    return;
  }
  if (isBlockedHostname(target.hostname)) {
    sendJson(res, 403, { ok: false, error: "Target host is blocked" });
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

    const headers = { ...CORS_HEADERS, "X-MangaFlow-Strategy": strategy };
    const ct = upstream.headers.get("content-type");
    if (ct) headers["Content-Type"] = ct;
    res.writeHead(upstream.status, headers);
    if (req.method === "HEAD" || !upstream.body) {
      res.end();
      return;
    }
    Readable.fromWeb(upstream.body).pipe(res);
  } catch (err) {
    sendJson(res, 502, {
      ok: false,
      error: err?.name === "AbortError" ? "Upstream timeout" : String(err?.message || err),
    });
  } finally {
    clearTimeout(timer);
  }
}

function serveStatic(res, pathname) {
  const rel = pathname === "/" ? "index.html" : pathname.replace(/^\/+/, "");
  const resolved = path.resolve(ROOT_DIR, rel);
  if (!resolved.startsWith(ROOT_DIR)) {
    res.writeHead(403);
    res.end("Forbidden");
    return;
  }
  if (!fs.existsSync(resolved) || fs.statSync(resolved).isDirectory()) {
    res.writeHead(404);
    res.end("Not Found");
    return;
  }
  const ext = path.extname(resolved).toLowerCase();
  res.writeHead(200, { "Content-Type": MIME[ext] || "application/octet-stream" });
  fs.createReadStream(resolved).pipe(res);
}

const server = http.createServer((req, res) => {
  const reqUrl = new URL(req.url || "/", `http://${req.headers.host || `${HOST}:${PORT}`}`);
  if (reqUrl.pathname === "/api/proxy") {
    handleProxy(req, res, reqUrl);
    return;
  }
  serveStatic(res, reqUrl.pathname);
});

server.listen(PORT, HOST, () => {
  console.log(`漫流 MangaFlow 本機閱讀器＋免 CORS 代理已啟動：http://${HOST}:${PORT}`);
  console.log(`代理端點：http://${HOST}:${PORT}/api/proxy?url={url}&referer={referer}`);
});
