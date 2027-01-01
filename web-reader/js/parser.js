const DIRECT_IMAGE_EXT_RE = /\.(jpe?g|png|webp|avif|bmp|gif)(\?.*)?$/i;
const CSS_URL_RE = /url\(\s*['"]?([^'")]+)['"]?\s*\)/gi;
const SCRIPT_IMG_RE = /https?:\/\/[^\s"'<>\\)]+?\.(?:jpe?g|png|webp|avif)(?:\?[^\s"'<>\\)]*)?/gi;
const CHAPTER_TEXT_RE =
  /(第\s*[\d一二三四五六七八九十百千零〇.]+\s*[話话回章卷集部篇]|\b(ch(apter)?|ep(isode)?|vol(ume)?|part)\s*\.?\s*#?\d+|\b\d+(\.\d+)?\s*[話话回章]|序章|楔子|番外|特別篇|特别篇|最終話|最终话|完結|完结|^\s*#?\d{1,4}(\.\d+)?\s*$)/i;
const CHAPTER_HREF_RE =
  /\/(chapter|chap|ch|ep|episode|read|viewer|comic|manga|vol)\/?[-_a-z0-9]*\d/i;
const PREV_RE =
  /(上一[話话章回頁页篇]|前一[話话章回]|prev(ious)?\s*(ch(apter)?|ep(isode)?|page)?|older|<<|‹|←)/i;
const NEXT_RE =
  /(下一[話话章回頁页篇]|後一[話话章回]|next\s*(ch(apter)?|ep(isode)?|page)?|newer|>>|›|→)/i;
const CATALOG_RE =
  /(目錄|目录|章節列表|章节列表|全部章節|全部章节|回到列表|返回目錄|chapters?|all chapters|table of contents|toc|index)/i;
const FIRST_NUM_RE = /(\d+(?:\.\d+)?)/;

export function hashId(input) {
  let h = 2166136261;
  const s = String(input || "").trim();
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return (h >>> 0).toString(16).padStart(8, "0") + "_" + s.length.toString(16);
}

export function normalizeHttpUrl(raw) {
  let trimmed = String(raw || "").trim();
  if (!trimmed) return null;
  if (trimmed.startsWith("//")) trimmed = "https:" + trimmed;
  else if (!trimmed.includes("://")) trimmed = "https://" + trimmed;
  try {
    const uri = new URL(trimmed);
    if (uri.protocol !== "http:" && uri.protocol !== "https:") return null;
    uri.hash = "";
    return uri.toString();
  } catch {
    return null;
  }
}

export function resolveUrl(baseUrl, candidate) {
  const trimmed = String(candidate || "").trim();
  if (
    !trimmed ||
    trimmed.startsWith("data:") ||
    trimmed.startsWith("javascript:") ||
    trimmed.startsWith("mailto:") ||
    trimmed.startsWith("tel:") ||
    trimmed.startsWith("#")
  ) {
    return "";
  }
  try {
    const resolved = baseUrl ? new URL(trimmed, baseUrl) : new URL(trimmed);
    if (resolved.protocol !== "http:" && resolved.protocol !== "https:") return "";
    resolved.hash = "";
    return resolved.toString();
  } catch {
    return "";
  }
}

export function hasValidProxyTemplate(template) {
  const t = String(template || "").trim();
  if (!t) return false;
  const sample = t
    .replaceAll("{url}", "https://example.com/a.jpg")
    .replaceAll("{encodedUrl}", "https%3A%2F%2Fexample.com%2Fa.jpg")
    .replaceAll("{referer}", "https://example.com/");
  return Boolean(normalizeHttpUrl(sample));
}

export function buildProxyUrl(template, targetUrl, referer = "") {
  const t = String(template || "").trim();
  if (!t) return targetUrl;
  const encodedUrl = encodeURIComponent(targetUrl);
  const encodedReferer = encodeURIComponent(referer);
  let out = t
    .replaceAll("{encodedUrl}", encodedUrl)
    .replaceAll("{url}", encodedUrl)
    .replaceAll("{encodedReferer}", encodedReferer)
    .replaceAll("{referer}", encodedReferer);
  if (!t.includes("{url}") && !t.includes("{encodedUrl}")) {
    const sep = out.endsWith("/") || out.endsWith("=") || out.endsWith("?")
      ? ""
      : out.includes("?")
        ? "&url="
        : "?url=";
    out += sep + encodedUrl;
  }
  return out;
}

export async function fetchPageViaSettings(rawUrl, settings, referer = "") {
  const normalized = normalizeHttpUrl(rawUrl);
  if (!normalized) {
    throw new Error("網址格式無效，請輸入正確的 http:// 或 https:// 網址");
  }

  if (DIRECT_IMAGE_EXT_RE.test(normalized) && !normalized.toLowerCase().includes(".html")) {
    return {
      url: normalized,
      title: normalized.split("/").pop()?.split("?")[0] || "單張圖片",
      coverUrl: normalized,
      author: "",
      description: "",
      pageType: "directImage",
      pages: [{ index: 0, imageUrl: normalized, referer: normalized, sourceTag: "direct" }],
      chapters: [],
      prevChapterUrl: null,
      nextChapterUrl: null,
      catalogUrl: null,
      filteredOutCount: 0,
      diagnostics: ["偵測為直接圖片連結"],
    };
  }

  const attempts = [];
  const validProxy = hasValidProxyTemplate(settings.proxyTemplate);

  if (settings.enableProxy && validProxy) {
    attempts.push({ label: "代理伺服器", url: buildProxyUrl(settings.proxyTemplate, normalized, referer || normalized) });
  }
  attempts.push({ label: "直連抓取", url: normalized });
  if (!settings.enableProxy && settings.fallbackToProxy && validProxy) {
    attempts.push({ label: "備援代理", url: buildProxyUrl(settings.proxyTemplate, normalized, referer || normalized) });
  }

  let lastError = "無法連線至目標網站";
  for (const attempt of attempts) {
    try {
      const resp = await fetch(attempt.url, { mode: "cors" });
      if (!resp.ok) {
        lastError = `${attempt.label}回傳 HTTP ${resp.status}`;
        continue;
      }
      const ctype = (resp.headers.get("content-type") || "").toLowerCase();
      if (ctype.startsWith("image/")) {
        return {
          url: normalized,
          title: normalized.split("/").pop()?.split("?")[0] || "單張圖片",
          coverUrl: normalized,
          author: "",
          description: "",
          pageType: "directImage",
          pages: [{ index: 0, imageUrl: normalized, referer: normalized, sourceTag: "direct" }],
          chapters: [],
          prevChapterUrl: null,
          nextChapterUrl: null,
          catalogUrl: null,
          filteredOutCount: 0,
          diagnostics: [`透過${attempt.label}偵測為直接圖片`],
        };
      }
      const html = await resp.text();
      return { html, finalUrl: normalized, usedVia: attempt.label };
    } catch (err) {
      lastError = `${attempt.label}失敗（可能是 CORS 跨網域限制）：${err.message || err}`;
    }
  }
  throw new Error(
    `${lastError}。建議至「設定」填入 Cloudflare Worker 代理網址，或切換至「貼上 HTML」直接解析。`
  );
}

export function parseHtmlDocument({ url, html, settings, mode = "auto" }) {
  const parser = new DOMParser();
  const doc = parser.parseFromString(html, "text/html");
  const baseUrl = normalizeHttpUrl(url) || "https://example.com/";
  const diagnostics = [];

  const title = extractTitle(doc, baseUrl);
  const description = extractDescription(doc);
  const author = extractAuthor(doc);
  const navLinks = extractNavLinks(doc, baseUrl);
  const chapters = extractChapters(doc, baseUrl);
  const imageOutcome = extractImages(doc, baseUrl, settings);
  const coverUrl = extractCoverUrl(doc, baseUrl, imageOutcome.pages);

  let pageType = "chapter";
  if (mode === "imagesOnly") {
    pageType = "chapter";
    diagnostics.push("使用者指定強制抓圖模式");
  } else if (mode === "chaptersOnly") {
    pageType = "catalog";
    diagnostics.push("使用者指定強制目錄模式");
  } else {
    const manyPages = imageOutcome.pages.length >= 3;
    const manyChapters = chapters.length >= 3;
    if (manyChapters && !manyPages) pageType = "catalog";
    else if (manyPages && !manyChapters) pageType = "chapter";
    else if (manyChapters && manyPages) {
      pageType = navLinks.prevUrl || navLinks.nextUrl ? "chapter" : "mixed";
    } else if (chapters.length > 0) pageType = "catalog";
  }

  diagnostics.push(`擷取圖片 ${imageOutcome.pages.length} 張（已過濾 ${imageOutcome.filteredCount} 張雜圖）`);
  if (chapters.length > 0) diagnostics.push(`辨識章節連結 ${chapters.length} 話`);
  if (navLinks.prevUrl || navLinks.nextUrl) {
    const parts = [];
    if (navLinks.prevUrl) parts.push("上一話");
    if (navLinks.nextUrl) parts.push("下一話");
    diagnostics.push(`偵測換話連結：${parts.join("、")}`);
  }
  if (imageOutcome.usedScriptFallback) {
    diagnostics.push("已啟用 Script / JSON 內嵌圖片掃描");
  }

  return {
    url: baseUrl,
    title,
    coverUrl,
    author,
    description,
    pageType,
    pages: imageOutcome.pages,
    chapters,
    prevChapterUrl: navLinks.prevUrl,
    nextChapterUrl: navLinks.nextUrl,
    catalogUrl: navLinks.catalogUrl,
    filteredOutCount: imageOutcome.filteredCount,
    diagnostics,
  };
}

function metaContent(doc, attr, value) {
  return (doc.querySelector(`meta[${attr}="${value}"]`)?.getAttribute("content") || "").trim();
}

function extractTitle(doc, url) {
  const candidates = [
    metaContent(doc, "property", "og:title"),
    metaContent(doc, "name", "twitter:title"),
    doc.querySelector("h1")?.textContent?.trim() || "",
    doc.querySelector("title")?.textContent?.trim() || "",
  ];
  for (const raw of candidates) {
    let t = raw.replace(/\s+/g, " ").trim();
    if (!t) continue;
    for (const sep of [" | ", " - ", " — ", " _ "]) {
      const idx = t.lastIndexOf(sep);
      if (idx >= 4) {
        t = t.slice(0, idx).trim();
        break;
      }
    }
    if (t) return t;
  }
  try {
    const u = new URL(url);
    return u.pathname.split("/").filter(Boolean).pop() || u.hostname;
  } catch {
    return "未命名漫畫";
  }
}

function extractDescription(doc) {
  const candidates = [
    metaContent(doc, "property", "og:description"),
    metaContent(doc, "name", "description"),
    doc.querySelector(".summary, .description, .synopsis, .intro")?.textContent?.trim() || "",
  ];
  for (const raw of candidates) {
    const cleaned = raw.replace(/\s+/g, " ").trim();
    if (cleaned.length >= 6) {
      return cleaned.length > 360 ? cleaned.slice(0, 360) + "…" : cleaned;
    }
  }
  return "";
}

function extractAuthor(doc) {
  const metaAuthor = metaContent(doc, "name", "author");
  if (metaAuthor) return metaAuthor;
  const el = doc.querySelector('.author, [rel="author"], .artist');
  if (el) {
    const t = (el.textContent || "").replace(/\s+/g, " ").trim();
    if (t && t.length <= 40) return t;
  }
  const body = doc.body?.textContent || "";
  const match = body.match(/(?:作者|Author)\s*[:：]\s*([^\n\r|/]{1,30})/);
  return match ? match[1].trim() : "";
}

function pickBestFromSrcset(srcset) {
  const parts = String(srcset || "").split(",");
  let bestUrl = "";
  let bestScore = -1;
  for (const part of parts) {
    const tokens = part.trim().split(/\s+/);
    if (!tokens[0]) continue;
    let score = 1;
    if (tokens[1]) {
      const desc = tokens[1].toLowerCase();
      const num = parseFloat(desc.replace(/[^0-9.]/g, ""));
      if (!Number.isNaN(num)) score = desc.endsWith("x") ? num * 1000 : num;
    }
    if (score >= bestScore) {
      bestScore = score;
      bestUrl = tokens[0];
    }
  }
  return bestUrl;
}

function pickBestImageUrl(el) {
  const attrs = [
    "data-original",
    "data-hi-res-src",
    "data-actualsrc",
    "data-lazy-src",
    "data-src",
    "data-url",
    "data-echo",
    "data-ks-lazyload",
    "data-img",
  ];
  for (const attr of attrs) {
    const v = (el.getAttribute(attr) || "").trim();
    if (v && !v.startsWith("data:")) return v;
  }
  const dSrcset = (el.getAttribute("data-srcset") || "").trim();
  if (dSrcset) {
    const best = pickBestFromSrcset(dSrcset);
    if (best) return best;
  }
  const srcset = (el.getAttribute("srcset") || "").trim();
  if (srcset) {
    const best = pickBestFromSrcset(srcset);
    if (best) return best;
  }
  return (el.getAttribute("src") || "").trim();
}

function extractCoverUrl(doc, baseUrl, pages) {
  const og = metaContent(doc, "property", "og:image");
  if (og) {
    const r = resolveUrl(baseUrl, og);
    if (r) return r;
  }
  const coverEl = doc.querySelector(".cover img, .comic-cover img, .manga-cover img, .poster img, .thumb img");
  if (coverEl) {
    const r = resolveUrl(baseUrl, pickBestImageUrl(coverEl));
    if (r) return r;
  }
  return pages[0]?.imageUrl || "";
}

function parseDim(raw) {
  if (!raw) return null;
  const n = parseInt(String(raw).toLowerCase().replace("px", "").trim(), 10);
  return Number.isFinite(n) && n > 0 ? n : null;
}

function shouldFilterOut(url, metaHint, widthHint, heightHint, settings) {
  const lower = url.toLowerCase();
  let pathOnly = lower;
  try {
    pathOnly = new URL(lower).pathname;
  } catch {
    // Keep lower.
  }
  if (settings.excludeGifAndSvg && (pathOnly.endsWith(".svg") || pathOnly.endsWith(".gif"))) {
    return true;
  }
  if (pathOnly.endsWith(".ico") || pathOnly.endsWith(".css") || pathOnly.endsWith(".js")) {
    return true;
  }
  if (widthHint && widthHint < settings.minImageDimension) return true;
  if (heightHint && heightHint < settings.minImageDimension) return true;

  for (const kw of settings.blockedKeywords || []) {
    const k = String(kw || "").trim().toLowerCase();
    if (!k) continue;
    if (lower.includes(k) || metaHint.includes(k)) return true;
  }
  return false;
}

function extractImages(doc, baseUrl, settings) {
  const selectors = [
    "#reader img, #reader source",
    ".reader img, .reader-content img, .reading-content img",
    ".chapter-content img, .chapter-images img, .comic-content img",
    ".webtoon img, .viewer img, .pages img, .page-list img",
    "article img, main img",
  ];
  let chosen = [];
  for (const sel of selectors) {
    const list = [...doc.querySelectorAll(sel)];
    if (list.length >= 2) {
      chosen = list;
      break;
    }
  }
  const elements =
    chosen.length > 0
      ? chosen
      : [...doc.querySelectorAll('picture source, img, [style*="background-image"]')];

  const seen = new Set();
  const pages = [];
  let filteredCount = 0;

  const tryAdd = (rawUrl, sourceTag, metaHint = "", widthHint = null, heightHint = null) => {
    const resolved = resolveUrl(baseUrl, rawUrl);
    if (!resolved) return;
    if (shouldFilterOut(resolved, metaHint, widthHint, heightHint, settings)) {
      filteredCount++;
      return;
    }
    if (!seen.has(resolved)) {
      seen.add(resolved);
      pages.push({
        index: pages.length,
        imageUrl: resolved,
        referer: baseUrl,
        sourceTag,
      });
    }
  };

  for (const el of elements) {
    const tag = el.tagName.toLowerCase();
    const w = parseDim(el.getAttribute("width") || el.getAttribute("data-width"));
    const h = parseDim(el.getAttribute("height") || el.getAttribute("data-height"));
    const hint = `${el.getAttribute("alt") || ""} ${el.getAttribute("class") || ""} ${el.getAttribute("id") || ""}`.toLowerCase();

    if (tag === "source") {
      const raw = pickBestFromSrcset(el.getAttribute("data-srcset") || el.getAttribute("srcset") || "") || el.getAttribute("src") || "";
      tryAdd(raw, "source", hint, w, h);
    } else if (tag === "img") {
      tryAdd(pickBestImageUrl(el), "img", hint, w, h);
    }

    const style = el.getAttribute("style") || "";
    if (style.includes("background-image")) {
      CSS_URL_RE.lastIndex = 0;
      let m;
      while ((m = CSS_URL_RE.exec(style)) !== null) {
        tryAdd(m[1], "css-bg", hint, w, h);
      }
    }
  }

  for (const ns of doc.querySelectorAll("noscript")) {
    const inner = ns.innerHTML || "";
    if (!inner.includes("<img")) continue;
    const sub = new DOMParser().parseFromString(inner, "text/html");
    for (const img of sub.querySelectorAll("img")) {
      tryAdd(
        pickBestImageUrl(img),
        "noscript",
        `${img.getAttribute("alt") || ""} ${img.getAttribute("class") || ""}`.toLowerCase(),
        parseDim(img.getAttribute("width")),
        parseDim(img.getAttribute("height"))
      );
    }
  }

  let usedScriptFallback = false;
  if (pages.length < 2) {
    for (const script of doc.querySelectorAll("script")) {
      const text = (script.textContent || "").replaceAll("\\/", "/");
      if (text.length < 20) continue;
      SCRIPT_IMG_RE.lastIndex = 0;
      let m;
      while ((m = SCRIPT_IMG_RE.exec(text)) !== null) {
        const before = pages.length;
        tryAdd(m[0], "script");
        if (pages.length > before) usedScriptFallback = true;
      }
    }
  }

  return { pages, filteredCount, usedScriptFallback };
}

function extractNavLinks(doc, baseUrl) {
  let prevUrl = null;
  let nextUrl = null;
  let catalogUrl = null;

  const relPrev = doc.querySelector('link[rel="prev"]')?.getAttribute("href");
  const relNext = doc.querySelector('link[rel="next"]')?.getAttribute("href");
  if (relPrev) {
    const r = resolveUrl(baseUrl, relPrev);
    if (r && r !== baseUrl) prevUrl = r;
  }
  if (relNext) {
    const r = resolveUrl(baseUrl, relNext);
    if (r && r !== baseUrl) nextUrl = r;
  }

  for (const a of doc.querySelectorAll("a[href]")) {
    const resolved = resolveUrl(baseUrl, a.getAttribute("href") || "");
    if (!resolved || resolved === baseUrl) continue;
    const combined = `${a.textContent || ""} ${a.getAttribute("title") || ""} ${a.getAttribute("aria-label") || ""} ${a.getAttribute("rel") || ""}`.trim();
    if (!prevUrl && PREV_RE.test(combined) && !combined.includes("上一頁")) prevUrl = resolved;
    if (!nextUrl && NEXT_RE.test(combined) && !combined.includes("下一頁")) nextUrl = resolved;
    if (!catalogUrl && CATALOG_RE.test(combined)) catalogUrl = resolved;
  }

  return { prevUrl, nextUrl, catalogUrl };
}

function extractChapters(doc, baseUrl) {
  let baseHost = "";
  try {
    baseHost = new URL(baseUrl).hostname.toLowerCase();
  } catch {
    baseHost = "";
  }

  const clusters = new Map();
  for (const a of doc.querySelectorAll("a[href]")) {
    const resolved = resolveUrl(baseUrl, a.getAttribute("href") || "");
    if (!resolved || resolved === baseUrl || DIRECT_IMAGE_EXT_RE.test(resolved)) continue;
    try {
      const host = new URL(resolved).hostname.toLowerCase();
      if (baseHost && host !== baseHost) continue;
    } catch {
      continue;
    }
    const text = (a.textContent || "").replace(/\s+/g, " ").trim();
    if (!text || text.length > 80) continue;
    if (!CHAPTER_TEXT_RE.test(text) && !CHAPTER_HREF_RE.test(resolved)) continue;

    let container = a.parentElement;
    let depth = 0;
    while (container && depth < 4) {
      const tag = container.tagName.toLowerCase();
      if (["ul", "ol", "nav", "tbody", "section", "div"].includes(tag) && container.querySelectorAll("a[href]").length >= 2) {
        break;
      }
      container = container.parentElement;
      depth++;
    }
    if (!container) continue;

    if (!clusters.has(container)) {
      clusters.set(container, { seen: new Set(), items: [], el: container });
    }
    const group = clusters.get(container);
    if (!group.seen.has(resolved)) {
      group.seen.add(resolved);
      group.items.push({
        title: text,
        url: resolved,
        bonus: CHAPTER_TEXT_RE.test(text) ? 2 : 1,
      });
    }
  }

  if (clusters.size === 0) return [];
  const ranked = [...clusters.values()].sort((a, b) => scoreCluster(b) - scoreCluster(a));
  const best = ranked[0];
  if (best.items.length < 2) return [];

  let items = best.items;
  const nums = items.map((c) => FIRST_NUM_RE.exec(c.title)?.[1]);
  if (nums.every(Boolean)) {
    const parsed = nums.map(Number);
    if (parsed[0] > parsed[parsed.length - 1]) items = [...items].reverse();
  }

  return items.map((item, idx) => ({
    id: hashId(item.url),
    title: item.title,
    url: item.url,
    order: idx,
    pages: [],
    prevChapterUrl: idx > 0 ? items[idx - 1].url : null,
    nextChapterUrl: idx < items.length - 1 ? items[idx + 1].url : null,
    catalogUrl: baseUrl,
  }));
}

function scoreCluster(group) {
  let score = group.items.reduce((sum, e) => sum + e.bonus, 0);
  const attrs = `${group.el.id || ""} ${group.el.className || ""}`.toLowerCase();
  if (/chapter|episode|comic-list|toc|list/.test(attrs)) score += 10;
  if (/footer|breadcrumb/.test(attrs)) score -= 10;
  return score;
}

export function resolveDisplayImageUrl(imageUrl, referer, settings) {
  if (!imageUrl) return "";
  if (
    imageUrl.startsWith("data:") ||
    imageUrl.startsWith("blob:") ||
    imageUrl.startsWith("./") ||
    imageUrl.startsWith("assets/")
  ) {
    return imageUrl;
  }
  if (settings.enableProxy && hasValidProxyTemplate(settings.proxyTemplate)) {
    return buildProxyUrl(settings.proxyTemplate, imageUrl, referer || imageUrl);
  }
  return imageUrl;
}

export function getFallbackProxyUrl(imageUrl, referer, settings) {
  if (!imageUrl || !settings.fallbackToProxy || !hasValidProxyTemplate(settings.proxyTemplate)) {
    return "";
  }
  if (
    imageUrl.startsWith("data:") ||
    imageUrl.startsWith("blob:") ||
    imageUrl.startsWith("./") ||
    imageUrl.startsWith("assets/")
  ) {
    return "";
  }
  return buildProxyUrl(settings.proxyTemplate, imageUrl, referer || imageUrl);
}

export async function detectSameOriginProxy() {
  if (typeof window === "undefined" || typeof fetch === "undefined") return null;
  const host = window.location.hostname || "";
  if (
    !host ||
    host.endsWith(".github.io") ||
    window.location.protocol === "file:"
  ) {
    return null;
  }
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 2000);
  try {
    const res = await fetch(`${window.location.origin}/api/proxy?ping=1`, {
      cache: "no-store",
      signal: controller.signal,
    });
    if (!res.ok) return null;
    const data = await res.json();
    if (data && data.ok === true && data.proxy === "mangaflow") {
      return {
        template: `${window.location.origin}/api/proxy?url={url}&referer={referer}`,
        runtime: data.runtime || "same-origin",
      };
    }
    return null;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}
