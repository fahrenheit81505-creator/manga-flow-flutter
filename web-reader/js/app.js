import {
  buildProxyUrl,
  detectSameOriginProxy,
  fetchPageViaSettings,
  getFallbackProxyUrl,
  hasValidProxyTemplate,
  hashId,
  normalizeHttpUrl,
  parseHtmlDocument,
  resolveDisplayImageUrl,
} from "./parser.js";
import {
  DEFAULT_SETTINGS,
  clearAllLocalData,
  loadComics,
  loadHistory,
  loadRecentUrls,
  loadSettings,
  saveComics,
  saveHistory,
  saveRecentUrls,
  saveSettings,
} from "./storage.js";
import { buildZipBlob, extractImagesFromZip } from "./zip-util.js";

const DEMO_COMIC_ID = "demo_starport_courier";

function buildDemoComic() {
  const now = new Date().toISOString();
  return {
    id: DEMO_COMIC_ID,
    title: "星港信差",
    sourceUrl: "demo://starport",
    coverUrl: "./assets/cover.jpg",
    author: "漫流示範工作室",
    description:
      "浮空港區第九燈塔的深夜，信差收到一封蓋有星軌火漆的神秘信件。本作品為內建示範漫畫，供您即時體驗條漫直向捲動、日漫右→左／左→右翻頁、快捷鍵與 CBZ 打包匯出。",
    isDemo: true,
    isEphemeral: false,
    addedAt: now,
    lastReadChapterId: null,
    lastReadPage: 0,
    lastReadTotalPages: 0,
    lastReadAt: null,
    chapters: [
      {
        id: "demo_ch_1",
        title: "第 1 話 · 霧夜來信",
        url: "demo://starport/chapter/1",
        order: 0,
        prevChapterUrl: null,
        nextChapterUrl: "demo://starport/chapter/2",
        pages: [
          { index: 0, imageUrl: "./assets/panel-1.jpg", referer: "", sourceTag: "demo" },
          { index: 1, imageUrl: "./assets/panel-2.jpg", referer: "", sourceTag: "demo" },
        ],
      },
      {
        id: "demo_ch_2",
        title: "第 2 話 · 晨光航道",
        url: "demo://starport/chapter/2",
        order: 1,
        prevChapterUrl: "demo://starport/chapter/1",
        nextChapterUrl: null,
        pages: [
          { index: 0, imageUrl: "./assets/panel-3.jpg", referer: "", sourceTag: "demo" },
          { index: 1, imageUrl: "./assets/cover.jpg", referer: "", sourceTag: "demo" },
        ],
      },
    ],
  };
}

function escapeHtml(raw) {
  return String(raw ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function formatHost(comic) {
  if (comic.isDemo) return "內建示範";
  if (comic.isEphemeral) return "本地檔案";
  try {
    return new URL(comic.sourceUrl).hostname;
  } catch {
    return comic.sourceUrl || "未知來源";
  }
}

function formatRelativeTime(iso) {
  if (!iso) return "";
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "";
  return `${String(d.getMonth() + 1).padStart(2, "0")}/${String(d.getDate()).padStart(2, "0")} ${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
}

function sanitizeFileName(raw) {
  return String(raw || "comic").replace(/[\\/:*?"<>|\r\n]+/g, "_").trim().slice(0, 64) || "comic";
}

const state = {
  tab: "bookshelf",
  settings: loadSettings(),
  comics: loadComics(),
  history: loadHistory(),
  recentUrls: loadRecentUrls(),
  shelfQuery: "",
  shelfFilter: "all",
  gridMode: true,
  importTab: "url",
  parseMode: "auto",
  lastParseResult: null,
  activeComicId: null,
  chapterDescending: false,
  reader: {
    open: false,
    comicId: null,
    chapter: null,
    pageIndex: 0,
    mode: "webtoon",
    bg: "black",
    zoom: 1,
    hudVisible: true,
  },
};

if (state.comics.length === 0) {
  state.comics = [buildDemoComic()];
  saveComics(state.comics);
}

const $ = (sel) => document.querySelector(sel);
const $$ = (sel) => [...document.querySelectorAll(sel)];

let toastTimer = null;
function showToast(msg) {
  const el = $("#toast");
  el.textContent = msg;
  el.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    el.hidden = true;
  }, 2600);
}

function applyTheme(theme) {
  state.settings.theme = theme;
  document.documentElement.setAttribute("data-theme", theme === "dark" ? "dark" : "light");
  const icon = $("#theme-icon");
  if (icon) {
    icon.innerHTML =
      theme === "dark"
        ? '<circle cx="12" cy="12" r="5"></circle><line x1="12" y1="1" x2="12" y2="3"></line><line x1="12" y1="21" x2="12" y2="23"></line><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line><line x1="1" y1="12" x2="3" y2="12"></line><line x1="21" y1="12" x2="23" y2="12"></line><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>'
        : '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>';
  }
  saveSettings(state.settings);
}

function switchView(name) {
  state.tab = name;
  $$(".view").forEach((v) => v.classList.toggle("is-active", v.id === `view-${name}`));
  $$(".nav-tab, .mobile-tab").forEach((btn) =>
    btn.classList.toggle("is-active", btn.dataset.tab === name)
  );
  if (name === "bookshelf") renderBookshelf();
  if (name === "import") renderRecentUrls();
  if (name === "history") renderHistory();
  if (name === "settings") renderSettings();
  window.scrollTo({ top: 0, behavior: "auto" });
}

function findComic(id) {
  return state.comics.find((c) => c.id === id) || null;
}

function renderBookshelf() {
  const grid = $("#comic-grid");
  const empty = $("#shelf-empty");
  const continueCard = $("#continue-card");

  const q = state.shelfQuery.trim().toLowerCase();
  const filtered = state.comics.filter((c) => {
    if (state.shelfFilter === "local" && !c.isDemo && !c.isEphemeral) return false;
    if (q) {
      return (
        c.title.toLowerCase().includes(q) ||
        (c.author || "").toLowerCase().includes(q) ||
        formatHost(c).toLowerCase().includes(q)
      );
    }
    return true;
  });

  // Continue reading banner
  const latest = [...state.comics]
    .filter((c) => c.lastReadAt && c.lastReadTotalPages > 0)
    .sort((a, b) => new Date(b.lastReadAt) - new Date(a.lastReadAt))[0];

  if (latest) {
    const ch = latest.chapters.find((x) => x.id === latest.lastReadChapterId) || latest.chapters[0];
    const ratio = Math.min(100, Math.round(((latest.lastReadPage + 1) / latest.lastReadTotalPages) * 100));
    const coverSrc = resolveDisplayImageUrl(latest.coverUrl, latest.sourceUrl, state.settings);
    continueCard.hidden = false;
    continueCard.innerHTML = `
      <img src="${escapeHtml(coverSrc)}" alt="${escapeHtml(latest.title)}" />
      <div class="continue-meta">
        <div class="continue-kicker">繼續閱讀</div>
        <div class="continue-title">${escapeHtml(latest.title)}</div>
        <div class="continue-sub">${escapeHtml(ch?.title || "")} · P.${latest.lastReadPage + 1}/${latest.lastReadTotalPages}</div>
        <div class="progress-track"><div class="progress-fill" style="width:${ratio}%"></div></div>
      </div>
      <span class="btn btn-primary btn-sm">續讀</span>
    `;
    continueCard.onclick = () => {
      if (ch) openReader(latest, ch, latest.lastReadPage || 0);
    };
  } else {
    continueCard.hidden = true;
  }

  grid.classList.toggle("is-list", !state.gridMode);
  if (filtered.length === 0) {
    grid.innerHTML = "";
    empty.hidden = false;
    return;
  }
  empty.hidden = true;

  grid.innerHTML = filtered
    .map((c) => {
      const cover = resolveDisplayImageUrl(c.coverUrl, c.sourceUrl, state.settings);
      const badge = c.isDemo ? "示範" : c.isEphemeral ? "本地" : `${c.chapters.length} 話`;
      const ratio =
        c.lastReadTotalPages > 0
          ? Math.min(100, Math.round(((c.lastReadPage + 1) / c.lastReadTotalPages) * 100))
          : 0;
      const meta =
        c.lastReadTotalPages > 0
          ? `讀至 P.${c.lastReadPage + 1}/${c.lastReadTotalPages}`
          : `${formatHost(c)} · ${c.chapters.length} 話`;
      return `
        <button type="button" class="comic-card" data-comic-id="${escapeHtml(c.id)}">
          <div class="comic-cover-wrap">
            <img src="${escapeHtml(cover)}" alt="${escapeHtml(c.title)}" loading="lazy" />
            <span class="cover-badge">${escapeHtml(badge)}</span>
            ${ratio > 0 ? `<span class="cover-progress"><span style="width:${ratio}%"></span></span>` : ""}
          </div>
          <div class="comic-card-info">
            <div class="comic-card-title">${escapeHtml(c.title)}</div>
            <div class="comic-card-meta">${escapeHtml(meta)}</div>
          </div>
        </button>
      `;
    })
    .join("");

  grid.querySelectorAll(".comic-card").forEach((card) => {
    card.addEventListener("click", () => openDetail(card.dataset.comicId));
  });
}

function openDetail(comicId) {
  const comic = findComic(comicId);
  if (!comic) return;
  state.activeComicId = comicId;
  renderDetail(comic);
  $$(".view").forEach((v) => v.classList.toggle("is-active", v.id === "view-detail"));
  window.scrollTo({ top: 0, behavior: "auto" });
}

function renderDetail(comic) {
  const host = $("#detail-content");
  const coverSrc = resolveDisplayImageUrl(comic.coverUrl, comic.sourceUrl, state.settings);
  const chapters = state.chapterDescending ? [...comic.chapters].reverse() : comic.chapters;
  const resumeCh =
    comic.chapters.find((c) => c.id === comic.lastReadChapterId) || comic.chapters[0];
  const hasResume = comic.lastReadChapterId && comic.lastReadTotalPages > 0;

  host.innerHTML = `
    <div class="detail-hero">
      <img class="detail-cover" src="${escapeHtml(coverSrc)}" alt="${escapeHtml(comic.title)}" />
      <div class="detail-info">
        <h1>${escapeHtml(comic.title)}</h1>
        ${comic.author ? `<p class="subtitle">${escapeHtml(comic.author)}</p>` : ""}
        <div class="detail-meta-tags">
          <span class="meta-tag">${escapeHtml(formatHost(comic))}</span>
          <span class="meta-tag">${comic.chapters.length} 話</span>
        </div>
        ${comic.description ? `<p class="detail-desc">${escapeHtml(comic.description)}</p>` : ""}
        <div class="hero-actions">
          <button type="button" class="btn btn-primary" id="detail-start-btn">${hasResume ? "繼續閱讀" : "開始閱讀"}</button>
          ${
            !comic.isDemo && !comic.isEphemeral
              ? `<a class="btn btn-outline" href="${escapeHtml(comic.sourceUrl)}" target="_blank" rel="noopener">開啟來源網頁</a>`
              : ""
          }
          <button type="button" class="btn btn-outline danger-outline" id="detail-remove-btn">移出書架</button>
        </div>
      </div>
    </div>

    <div class="row-between" style="margin-bottom:12px">
      <h2 style="margin:0">章節列表（${comic.chapters.length}）</h2>
      <button type="button" class="btn btn-subtle btn-sm" id="detail-sort-btn">${state.chapterDescending ? "改為正序" : "改為倒序"}</button>
    </div>

    <div class="chapter-list">
      ${chapters
        .map((ch) => {
          const isLast = comic.lastReadChapterId === ch.id;
          const info = [
            ch.pages?.length ? `${ch.pages.length} 頁` : "點擊自動抓圖",
            isLast ? "上次讀到" : "",
          ]
            .filter(Boolean)
            .join(" · ");
          return `
            <div class="chapter-row ${isLast ? "is-last-read" : ""}">
              <button type="button" class="chapter-main" data-ch-id="${escapeHtml(ch.id)}">
                <strong>${escapeHtml(ch.title)}</strong>
                <span>${escapeHtml(info)}</span>
              </button>
              <button type="button" class="btn btn-outline btn-sm" data-export-ch-id="${escapeHtml(ch.id)}">匯出 CBZ</button>
            </div>
          `;
        })
        .join("")}
    </div>
  `;

  $("#detail-start-btn").onclick = () => {
    if (resumeCh) openReader(comic, resumeCh, hasResume ? comic.lastReadPage : 0);
  };
  $("#detail-sort-btn").onclick = () => {
    state.chapterDescending = !state.chapterDescending;
    renderDetail(comic);
  };
  $("#detail-remove-btn").onclick = () => {
    state.comics = state.comics.filter((c) => c.id !== comic.id);
    saveComics(state.comics);
    showToast(`已移除「${comic.title}」`);
    switchView("bookshelf");
  };

  host.querySelectorAll("[data-ch-id]").forEach((btn) => {
    btn.onclick = () => {
      const ch = comic.chapters.find((x) => x.id === btn.dataset.chId);
      if (ch) openReader(comic, ch, comic.lastReadChapterId === ch.id ? comic.lastReadPage : 0);
    };
  });

  host.querySelectorAll("[data-export-ch-id]").forEach((btn) => {
    btn.onclick = () => {
      const ch = comic.chapters.find((x) => x.id === btn.dataset.exportChId);
      if (ch) exportChapterAsCbz(comic, ch);
    };
  });
}

async function exportChapterAsCbz(comic, chapter) {
  if (!chapter.pages || chapter.pages.length === 0) {
    showToast("請先開啟此章節抓圖後再匯出 CBZ");
    return;
  }
  showToast("正在打包 CBZ…");
  const files = [];
  for (let i = 0; i < chapter.pages.length; i++) {
    const page = chapter.pages[i];
    const primaryUrl = resolveDisplayImageUrl(page.imageUrl, page.referer, state.settings);
    const fallbackUrl = getFallbackProxyUrl(page.imageUrl, page.referer, state.settings);
    const candidates = [primaryUrl, fallbackUrl].filter(
      (u, idx, arr) => Boolean(u) && arr.indexOf(u) === idx
    );
    for (const url of candidates) {
      try {
        const resp = await fetch(url);
        if (!resp.ok) continue;
        const buf = new Uint8Array(await resp.arrayBuffer());
        const extMatch = (page.imageUrl.split("?")[0].match(/\.(jpe?g|png|webp|avif|gif|bmp)$/i) || [])[1];
        const ext = extMatch ? extMatch.toLowerCase() : "jpg";
        files.push({
          name: `${String(i + 1).padStart(4, "0")}.${ext}`,
          bytes: buf,
        });
        break;
      } catch {
        // Try fallback candidate if available.
      }
    }
  }
  if (files.length === 0) {
    showToast("圖片受 CORS 限制無法讀取打包，建議使用原生 App 或設定代理");
    return;
  }
  const xml = `<?xml version="1.0" encoding="utf-8"?><ComicInfo><Series>${escapeHtml(comic.title)}</Series><Title>${escapeHtml(chapter.title)}</Title><PageCount>${files.length}</PageCount></ComicInfo>`;
  files.push({ name: "ComicInfo.xml", bytes: new TextEncoder().encode(xml) });

  const blob = buildZipBlob(files);
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = `${sanitizeFileName(comic.title)} - ${sanitizeFileName(chapter.title)}.cbz`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  showToast(`已打包匯出 ${files.length - 1} 頁 CBZ`);
}

// Import Logic
function renderRecentUrls() {
  const wrap = $("#recent-urls-wrap");
  const list = $("#recent-url-list");
  if (!state.recentUrls.length) {
    wrap.hidden = true;
    return;
  }
  wrap.hidden = false;
  list.innerHTML = state.recentUrls
    .map(
      (u) =>
        `<li><button type="button" class="recent-url-item" data-url="${escapeHtml(u)}">${escapeHtml(u)}</button></li>`
    )
    .join("");
  list.querySelectorAll(".recent-url-item").forEach((btn) => {
    btn.onclick = () => {
      $("#import-url-input").value = btn.dataset.url;
      switchImportSubtab("url");
      runUrlParse();
    };
  });
}

function switchImportSubtab(name) {
  state.importTab = name;
  $$("[data-import-tab]").forEach((b) =>
    b.classList.toggle("is-active", b.dataset.importTab === name)
  );
  $$(".import-pane").forEach((p) =>
    p.classList.toggle("is-active", p.id === `pane-${name}`)
  );
  $("#import-error").hidden = true;
}

function setImportLoading(loading) {
  $("#import-loading").hidden = !loading;
}

function showImportError(msg) {
  const el = $("#import-error");
  el.textContent = msg;
  el.hidden = false;
}

function recordRecentUrl(url) {
  state.recentUrls = [url, ...state.recentUrls.filter((u) => u !== url)].slice(0, 12);
  saveRecentUrls(state.recentUrls);
  renderRecentUrls();
}

async function runUrlParse() {
  const raw = $("#import-url-input").value.trim();
  const normalized = normalizeHttpUrl(raw);
  $("#import-error").hidden = true;
  $("#parse-preview").hidden = true;
  if (!normalized) {
    showImportError("請輸入有效的 http:// 或 https:// 網址");
    return;
  }
  setImportLoading(true);
  try {
    const fetched = await fetchPageViaSettings(normalized, state.settings);
    const result = fetched.html !== undefined
      ? parseHtmlDocument({
          url: fetched.finalUrl,
          html: fetched.html,
          settings: state.settings,
          mode: state.parseMode,
        })
      : fetched;
    if (fetched.usedVia) result.diagnostics.unshift(`透過${fetched.usedVia}取得網頁`);
    recordRecentUrl(result.url);
    state.lastParseResult = result;
    renderParsePreview(result);
  } catch (err) {
    showImportError(err.message || String(err));
  } finally {
    setImportLoading(false);
  }
}

function runHtmlParse() {
  const baseUrl = $("#html-base-url").value.trim() || "https://example.com/";
  const html = $("#html-source-input").value.trim();
  $("#import-error").hidden = true;
  $("#parse-preview").hidden = true;
  if (!html) {
    showImportError("請先貼上網頁 HTML 原始碼");
    return;
  }
  const result = parseHtmlDocument({
    url: baseUrl,
    html,
    settings: state.settings,
    mode: state.parseMode,
  });
  state.lastParseResult = result;
  renderParsePreview(result);
}

function buildComicFromResult(result) {
  const now = new Date().toISOString();
  const comicId = hashId(result.url);
  const useChapters =
    (result.pageType === "catalog" || result.pageType === "mixed") &&
    result.chapters.length > 0;
  const chapters = useChapters
    ? result.chapters
    : [
        {
          id: hashId(result.url),
          title: result.title || "第 1 話",
          url: result.url,
          order: 0,
          pages: result.pages,
          prevChapterUrl: result.prevChapterUrl,
          nextChapterUrl: result.nextChapterUrl,
          catalogUrl: result.catalogUrl,
        },
      ];
  return {
    id: comicId,
    title: result.title || "未命名作品",
    sourceUrl: result.url,
    coverUrl: result.coverUrl || result.pages[0]?.imageUrl || "./assets/cover.jpg",
    author: result.author || "",
    description: result.description || "",
    isDemo: false,
    isEphemeral: false,
    addedAt: now,
    lastReadChapterId: null,
    lastReadPage: 0,
    lastReadTotalPages: 0,
    lastReadAt: null,
    chapters,
  };
}

function saveComicToShelf(comic) {
  const idx = state.comics.findIndex((c) => c.id === comic.id);
  if (idx >= 0) {
    state.comics[idx] = { ...state.comics[idx], ...comic };
  } else {
    state.comics.unshift(comic);
  }
  saveComics(state.comics);
  return state.comics.find((c) => c.id === comic.id);
}

function renderParsePreview(res) {
  const box = $("#parse-preview");
  const typeLabel =
    {
      catalog: "作品目錄",
      chapter: "單話閱讀",
      mixed: "目錄＋圖片",
      directImage: "單張圖片",
    }[res.pageType] || "解析結果";
  const coverSrc = resolveDisplayImageUrl(res.coverUrl || "./assets/cover.jpg", res.url, state.settings);

  box.hidden = false;
  box.innerHTML = `
    <div class="preview-header">
      <img class="preview-cover" src="${escapeHtml(coverSrc)}" data-orig-src="${escapeHtml(res.coverUrl || "./assets/cover.jpg")}" data-referer="${escapeHtml(res.url)}" alt="封面預覽" />
      <div style="flex:1;min-width:220px">
        <span class="meta-tag">${escapeHtml(typeLabel)}</span>
        <h2 style="margin:8px 0 4px">${escapeHtml(res.title)}</h2>
        ${res.author ? `<p class="subtitle" style="margin-bottom:6px">作者：${escapeHtml(res.author)}</p>` : ""}
        <p style="margin:0;color:var(--accent);font-weight:700;font-size:13.5px">圖片 ${res.pages.length} 張 · 章節 ${res.chapters.length} 話</p>
        ${res.description ? `<p class="hint-text" style="margin-top:6px">${escapeHtml(res.description)}</p>` : ""}
      </div>
    </div>
    <div class="diag-row">
      ${res.diagnostics.map((d) => `<span class="diag-tag">${escapeHtml(d)}</span>`).join("")}
    </div>
    ${
      res.pages.length
        ? `<h3>圖片預覽（前 ${Math.min(8, res.pages.length)} 張）</h3>
           <div class="preview-thumbs">
             ${res.pages
               .slice(0, 8)
               .map((p) => {
                 const s = resolveDisplayImageUrl(p.imageUrl, p.referer, state.settings);
                 return `<img src="${escapeHtml(s)}" data-orig-src="${escapeHtml(p.imageUrl)}" data-referer="${escapeHtml(p.referer || res.url)}" alt="P.${p.index + 1}" loading="lazy" />`;
               })
               .join("")}
           </div>`
        : ""
    }
    ${
      res.chapters.length
        ? `<h3>偵測章節（前 ${Math.min(8, res.chapters.length)} 話）</h3>
           <div class="diag-row">
             ${res.chapters
               .slice(0, 8)
               .map((ch) => `<span class="diag-tag">${escapeHtml(ch.title)}</span>`)
               .join("")}
           </div>`
        : ""
    }
    <div class="hero-actions">
      <button type="button" class="btn btn-outline" id="preview-add-btn">加入書架</button>
      <button type="button" class="btn btn-primary" id="preview-read-btn" ${res.pages.length === 0 && res.chapters.length === 0 ? "disabled" : ""}>立即閱讀</button>
    </div>
  `;

  $("#preview-add-btn").onclick = () => {
    const saved = saveComicToShelf(buildComicFromResult(res));
    showToast(`已加入書架：${saved.title}`);
    openDetail(saved.id);
  };
  $("#preview-read-btn").onclick = () => {
    const saved = saveComicToShelf(buildComicFromResult(res));
    if (res.pages.length > 0) {
      openReader(saved, {
        id: hashId(res.url),
        title: res.title,
        url: res.url,
        order: 0,
        pages: res.pages,
        prevChapterUrl: res.prevChapterUrl,
        nextChapterUrl: res.nextChapterUrl,
      });
    } else if (saved.chapters.length > 0) {
      openReader(saved, saved.chapters[0]);
    }
  };
}

async function handleLocalFiles(fileList) {
  const files = [...fileList];
  if (!files.length) return;
  $("#import-error").hidden = true;
  setImportLoading(true);
  try {
    const zipFile = files.find((f) => /\.(cbz|zip)$/i.test(f.name));
    let pages = [];
    let title = "";
    if (zipFile) {
      const extracted = await extractImagesFromZip(zipFile);
      if (!extracted.length) throw new Error("壓縮檔內沒有找到圖片檔案");
      pages = extracted.map((e, i) => ({
        index: i,
        imageUrl: e.url,
        referer: "",
        sourceTag: "cbz",
      }));
      title = zipFile.name.replace(/\.(cbz|zip)$/i, "");
    } else {
      const images = files
        .filter((f) => f.type.startsWith("image/"))
        .sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
      if (!images.length) throw new Error("請選擇圖片檔或 .cbz / .zip 壓縮檔");
      pages = images.map((f, i) => ({
        index: i,
        imageUrl: URL.createObjectURL(f),
        referer: "",
        sourceTag: "local",
      }));
      title = images.length === 1 ? images[0].name : `本地圖集（${images.length} 頁）`;
    }

    const comic = {
      id: hashId(`local_${title}_${Date.now()}`),
      title,
      sourceUrl: `local://${title}`,
      coverUrl: pages[0].imageUrl,
      author: "本地檔案",
      description: `已於瀏覽器本地載入 ${pages.length} 頁（重新整理頁面後需重新開啟）。`,
      isDemo: false,
      isEphemeral: true,
      addedAt: new Date().toISOString(),
      lastReadChapterId: null,
      lastReadPage: 0,
      lastReadTotalPages: 0,
      chapters: [
        {
          id: hashId(`local_ch_${Date.now()}`),
          title,
          url: `local://${title}`,
          order: 0,
          pages,
        },
      ],
    };
    state.comics.unshift(comic);
    showToast(`已開啟本地漫畫「${title}」（${pages.length} 頁）`);
    openReader(comic, comic.chapters[0], 0);
  } catch (err) {
    switchView("import");
    switchImportSubtab("file");
    showImportError(err.message || String(err));
  } finally {
    setImportLoading(false);
  }
}

// Reader
function openReader(comic, chapter, startPage = 0) {
  state.reader = {
    open: true,
    comicId: comic.id,
    chapter,
    pageIndex: startPage,
    mode: state.settings.defaultReadingMode,
    bg: state.settings.readerBackground,
    zoom: 1,
    hudVisible: true,
  };
  const overlay = $("#reader-overlay");
  overlay.hidden = false;
  overlay.dataset.bg = state.reader.bg;
  overlay.classList.remove("hud-hidden");
  document.body.style.overflow = "hidden";
  $("#reader-comic-title").textContent = comic.title;
  $("#reader-chapter-title").textContent = chapter.title;
  syncReaderModeButtons();

  if (!chapter.pages || chapter.pages.length === 0) {
    loadRemoteChapterInReader(comic, chapter);
  } else {
    state.reader.pageIndex = Math.max(0, Math.min(startPage, chapter.pages.length - 1));
    renderReaderStage();
    recordProgress();
    prefetchAround(state.reader.pageIndex);
  }
}

function closeReader() {
  recordProgress();
  state.reader.open = false;
  $("#reader-overlay").hidden = true;
  document.body.style.overflow = "";
  if (document.fullscreenElement) {
    document.exitFullscreen().catch(() => {});
  }
  if (state.tab === "bookshelf") renderBookshelf();
  if (state.tab === "history") renderHistory();
  if (state.activeComicId) {
    const c = findComic(state.activeComicId);
    if (c && $("#view-detail").classList.contains("is-active")) renderDetail(c);
  }
}

async function loadRemoteChapterInReader(comic, chapter) {
  const stage = $("#reader-stage");
  stage.innerHTML = `<div class="page-error-box"><span class="spinner" style="display:inline-block;margin-bottom:10px"></span><br>正在抓取「${escapeHtml(chapter.title)}」圖片…</div>`;
  try {
    const fetched = await fetchPageViaSettings(chapter.url, state.settings, comic.sourceUrl);
    const parsed = fetched.html !== undefined
      ? parseHtmlDocument({
          url: fetched.finalUrl,
          html: fetched.html,
          settings: state.settings,
          mode: "imagesOnly",
        })
      : fetched;
    const updatedCh = {
      ...chapter,
      pages: parsed.pages,
      prevChapterUrl: parsed.prevChapterUrl || chapter.prevChapterUrl,
      nextChapterUrl: parsed.nextChapterUrl || chapter.nextChapterUrl,
    };
    const cIdx = state.comics.findIndex((c) => c.id === comic.id);
    if (cIdx >= 0) {
      const chIdx = state.comics[cIdx].chapters.findIndex((x) => x.id === chapter.id);
      if (chIdx >= 0) state.comics[cIdx].chapters[chIdx] = updatedCh;
      else state.comics[cIdx].chapters.push(updatedCh);
      saveComics(state.comics);
    }
    state.reader.chapter = updatedCh;
    state.reader.pageIndex = 0;
    renderReaderStage();
    recordProgress();
    prefetchAround(0);
  } catch (err) {
    stage.innerHTML = `<div class="page-error-box">抓取失敗：${escapeHtml(err.message || err)}<br><br><button type="button" class="hud-btn" id="retry-ch-btn">重試</button></div>`;
    $("#retry-ch-btn")?.addEventListener("click", () => loadRemoteChapterInReader(comic, chapter));
  }
}

function prefetchAround(idx) {
  const pages = state.reader.chapter?.pages || [];
  const end = Math.min(pages.length - 1, idx + state.settings.prefetchAheadCount);
  for (let i = Math.max(0, idx - 1); i <= end; i++) {
    const url = resolveDisplayImageUrl(pages[i].imageUrl, pages[i].referer, state.settings);
    if (!url) continue;
    const img = new Image();
    img.src = url;
  }
}

function syncReaderModeButtons() {
  $$(".hud-mode-btn").forEach((b) =>
    b.classList.toggle("is-active", b.dataset.readerMode === state.reader.mode)
  );
  $("#reader-zoom-label").textContent = `${Math.round(state.reader.zoom * 100)}%`;
}

function updateReaderSlider() {
  const total = state.reader.chapter?.pages?.length || 0;
  const slider = $("#reader-page-slider");
  slider.min = "0";
  slider.max = String(Math.max(0, total - 1));
  slider.value = String(Math.min(state.reader.pageIndex, Math.max(0, total - 1)));
  $("#reader-page-current").textContent = `P.${state.reader.pageIndex + 1}`;
  $("#reader-page-total").textContent = String(Math.max(1, total));
}

function renderReaderStage() {
  const stage = $("#reader-stage");
  const pages = state.reader.chapter?.pages || [];
  updateReaderSlider();

  if (!pages.length) {
    stage.innerHTML = `<div class="page-error-box">此頁面沒有擷取到符合條件的漫畫圖片。<br>請至設定調低最小尺寸門檻或啟用代理。</div>`;
    return;
  }

  if (state.reader.mode === "webtoon") {
    const widthPct = Math.round(state.reader.zoom * 100);
    stage.innerHTML = `
      <div class="webtoon-stack" id="webtoon-stack" style="width:${widthPct}%;max-width:${state.reader.zoom > 1 ? "none" : "880px"}">
        ${pages
          .map((p, i) => {
            const src = resolveDisplayImageUrl(p.imageUrl, p.referer, state.settings);
            return `<img class="webtoon-page-img" data-page-idx="${i}" src="${escapeHtml(src)}" data-orig-src="${escapeHtml(p.imageUrl)}" data-referer="${escapeHtml(p.referer || state.reader.chapter.url)}" alt="第 ${i + 1} 頁" loading="${i <= 2 ? "eager" : "lazy"}" />`;
          })
          .join("")}
        <div class="chapter-end-bar">
          <div>本章閱讀完畢：${escapeHtml(state.reader.chapter.title)}</div>
          <div class="chapter-end-btns">
            <button type="button" class="hud-btn" id="end-prev-ch">← 上一話</button>
            <button type="button" class="btn btn-primary btn-sm" id="end-next-ch">下一話 →</button>
          </div>
        </div>
      </div>
    `;
    $("#end-prev-ch").onclick = () => goAdjacentChapter(false);
    $("#end-next-ch").onclick = () => goAdjacentChapter(true);
    stage.onclick = (e) => {
      if (e.target.closest("button")) return;
      toggleReaderHud();
    };
    stage.onscroll = () => {
      const max = stage.scrollHeight - stage.clientHeight;
      if (max > 0 && pages.length > 1) {
        const est = Math.round(Math.min(1, Math.max(0, stage.scrollTop / max)) * (pages.length - 1));
        if (est !== state.reader.pageIndex) {
          state.reader.pageIndex = est;
          updateReaderSlider();
          prefetchAround(est);
          recordProgress();
        }
      }
    };
    if (state.reader.pageIndex > 0) {
      requestAnimationFrame(() => {
        const target = stage.querySelector(`[data-page-idx="${state.reader.pageIndex}"]`);
        target?.scrollIntoView({ behavior: "auto" });
      });
    } else {
      stage.scrollTop = 0;
    }
  } else {
    const p = pages[state.reader.pageIndex];
    const src = resolveDisplayImageUrl(p.imageUrl, p.referer, state.settings);
    const scaleStyle = `transform: scale(${state.reader.zoom}); transform-origin: center top;`;
    stage.onscroll = null;
    stage.innerHTML = `
      <div class="manga-page-view" id="manga-page-view">
        <img class="manga-page-img" style="${scaleStyle}" src="${escapeHtml(src)}" data-orig-src="${escapeHtml(p.imageUrl)}" data-referer="${escapeHtml(p.referer || state.reader.chapter.url)}" alt="第 ${state.reader.pageIndex + 1} 頁" />
      </div>
    `;
    stage.onclick = (e) => {
      const rect = stage.getBoundingClientRect();
      const relX = (e.clientX - rect.left) / rect.width;
      if (relX < 0.28) {
        stepPage(state.reader.mode === "mangaRtl" ? 1 : -1);
      } else if (relX > 0.72) {
        stepPage(state.reader.mode === "mangaRtl" ? -1 : 1);
      } else {
        toggleReaderHud();
      }
    };
  }
}

function toggleReaderHud() {
  state.reader.hudVisible = !state.reader.hudVisible;
  $("#reader-overlay").classList.toggle("hud-hidden", !state.reader.hudVisible);
}

function stepPage(delta) {
  const pages = state.reader.chapter?.pages || [];
  const next = state.reader.pageIndex + delta;
  if (next >= 0 && next < pages.length) {
    state.reader.pageIndex = next;
    renderReaderStage();
    prefetchAround(next);
    recordProgress();
  } else if (next >= pages.length) {
    goAdjacentChapter(true);
  } else {
    goAdjacentChapter(false);
  }
}

function goAdjacentChapter(isNext) {
  const comic = findComic(state.reader.comicId);
  if (!comic) return;
  const idx = comic.chapters.findIndex((c) => c.id === state.reader.chapter.id);
  const targetIdx = isNext ? idx + 1 : idx - 1;
  if (targetIdx >= 0 && targetIdx < comic.chapters.length) {
    openReader(comic, comic.chapters[targetIdx], 0);
    return;
  }
  const url = isNext ? state.reader.chapter.nextChapterUrl : state.reader.chapter.prevChapterUrl;
  if (!url || url.startsWith("demo://")) {
    showToast(isNext ? "已經是最後一話了" : "已經是第一話了");
    return;
  }
  const newCh = {
    id: hashId(url),
    title: isNext ? "下一話" : "上一話",
    url,
    order: isNext ? comic.chapters.length : 0,
    pages: [],
    prevChapterUrl: isNext ? state.reader.chapter.url : null,
    nextChapterUrl: !isNext ? state.reader.chapter.url : null,
  };
  openReader(comic, newCh, 0);
}

function recordProgress() {
  const comic = findComic(state.reader.comicId);
  const ch = state.reader.chapter;
  if (!comic || !ch || !ch.pages?.length) return;
  const now = new Date().toISOString();
  comic.lastReadChapterId = ch.id;
  comic.lastReadPage = state.reader.pageIndex;
  comic.lastReadTotalPages = ch.pages.length;
  comic.lastReadAt = now;
  saveComics(state.comics);

  if (!comic.isEphemeral) {
    state.history = [
      {
        comicId: comic.id,
        comicTitle: comic.title,
        coverUrl: comic.coverUrl,
        chapterId: ch.id,
        chapterTitle: ch.title,
        pageIndex: state.reader.pageIndex,
        totalPages: ch.pages.length,
        readAt: now,
      },
      ...state.history.filter((h) => h.comicId !== comic.id),
    ];
    saveHistory(state.history);
  }
}

// History
function renderHistory() {
  const list = $("#history-list");
  const empty = $("#history-empty");
  if (!state.history.length) {
    list.innerHTML = "";
    empty.hidden = false;
    return;
  }
  empty.hidden = true;
  list.innerHTML = state.history
    .map((h) => {
      const pct = h.totalPages > 0 ? Math.round(((h.pageIndex + 1) / h.totalPages) * 100) : 0;
      const cover = resolveDisplayImageUrl(h.coverUrl, "", state.settings);
      return `
        <div class="history-item">
          <img src="${escapeHtml(cover)}" alt="${escapeHtml(h.comicTitle)}" />
          <div class="history-body" data-resume-id="${escapeHtml(h.comicId)}">
            <strong>${escapeHtml(h.comicTitle)}</strong>
            <div class="history-sub">${escapeHtml(h.chapterTitle)}</div>
            <div class="progress-track"><div class="progress-fill" style="width:${pct}%"></div></div>
            <div class="history-foot">
              <span>P.${h.pageIndex + 1} / ${h.totalPages}</span>
              <span>${escapeHtml(formatRelativeTime(h.readAt))}</span>
            </div>
          </div>
          <button type="button" class="btn btn-subtle btn-sm" data-del-history="${escapeHtml(h.comicId)}">移除</button>
        </div>
      `;
    })
    .join("");

  list.querySelectorAll("[data-resume-id]").forEach((el) => {
    el.onclick = () => {
      const h = state.history.find((x) => x.comicId === el.dataset.resumeId);
      const comic = findComic(el.dataset.resumeId);
      if (!comic || !h) {
        showToast("作品已移出書架，請重新匯入");
        return;
      }
      const ch = comic.chapters.find((x) => x.id === h.chapterId) || comic.chapters[0];
      if (ch) openReader(comic, ch, h.pageIndex);
    };
  });
  list.querySelectorAll("[data-del-history]").forEach((btn) => {
    btn.onclick = () => {
      state.history = state.history.filter((x) => x.comicId !== btn.dataset.delHistory);
      saveHistory(state.history);
      renderHistory();
    };
  });
}

// Settings
function renderSettings() {
  const s = state.settings;
  $$("#setting-reading-mode .chip").forEach((b) =>
    b.classList.toggle("is-active", b.dataset.value === s.defaultReadingMode)
  );
  $$("#setting-reader-bg .chip").forEach((b) =>
    b.classList.toggle("is-active", b.dataset.value === s.readerBackground)
  );
  $$("#setting-theme .chip").forEach((b) =>
    b.classList.toggle("is-active", b.dataset.value === s.theme)
  );
  $("#setting-prefetch").value = String(s.prefetchAheadCount);
  $("#setting-prefetch-val").textContent = `${s.prefetchAheadCount} 頁`;
  $("#setting-enable-proxy").checked = Boolean(s.enableProxy);
  $("#setting-fallback-proxy").checked = Boolean(s.fallbackToProxy);
  $("#setting-proxy-template").value = s.proxyTemplate || "";
  $("#setting-min-dim").value = String(s.minImageDimension);
  $("#setting-min-dim-val").textContent = `${s.minImageDimension} px`;
  $("#setting-exclude-gif").checked = Boolean(s.excludeGifAndSvg);
  $("#setting-blocked-keywords").value = (s.blockedKeywords || []).join(", ");
}

function bindEvents() {
  // Nav tabs
  $$(".nav-tab, .mobile-tab").forEach((btn) => {
    btn.onclick = () => switchView(btn.dataset.tab);
  });
  $("#brand-home-btn").onclick = () => switchView("bookshelf");
  $("#hero-import-btn").onclick = () => switchView("import");
  $("#empty-import-btn").onclick = () => switchView("import");
  $("#detail-back-btn").onclick = () => switchView("bookshelf");

  $("#theme-toggle-btn").onclick = () =>
    applyTheme(state.settings.theme === "dark" ? "light" : "dark");

  // Downloads modal
  $("#open-downloads-btn").onclick = () => ($("#downloads-modal").hidden = false);
  $("#close-downloads-btn").onclick = () => ($("#downloads-modal").hidden = true);
  $("#downloads-modal").onclick = (e) => {
    if (e.target === $("#downloads-modal")) $("#downloads-modal").hidden = true;
  };

  // Shelf controls
  $("#shelf-search").oninput = (e) => {
    state.shelfQuery = e.target.value;
    renderBookshelf();
  };
  $$("[data-filter]").forEach((btn) => {
    btn.onclick = () => {
      state.shelfFilter = btn.dataset.filter;
      $$("[data-filter]").forEach((b) =>
        b.classList.toggle("is-active", b.dataset.filter === state.shelfFilter)
      );
      renderBookshelf();
    };
  });
  $("#view-mode-btn").onclick = () => {
    state.gridMode = !state.gridMode;
    renderBookshelf();
  };
  $("#quick-file-input").onchange = (e) => handleLocalFiles(e.target.files);
  $("#empty-restore-demo-btn").onclick = () => {
    saveComicToShelf(buildDemoComic());
    renderBookshelf();
    showToast("已載入示範漫畫《星港信差》");
  };

  // Import controls
  $$("[data-import-tab]").forEach((btn) => {
    btn.onclick = () => switchImportSubtab(btn.dataset.importTab);
  });
  $$("[data-parse-mode]").forEach((btn) => {
    btn.onclick = () => {
      state.parseMode = btn.dataset.parseMode;
      $$("[data-parse-mode]").forEach((b) =>
        b.classList.toggle("is-active", b.dataset.parseMode === state.parseMode)
      );
    };
  });
  $("#paste-url-btn").onclick = async () => {
    try {
      const text = await navigator.clipboard.readText();
      if (text) $("#import-url-input").value = text.trim();
      else showToast("剪貼簿目前為空");
    } catch {
      showToast("瀏覽器未授權讀取剪貼簿，請直接 Ctrl+V 貼上");
    }
  };
  $("#run-url-parse-btn").onclick = runUrlParse;
  $("#import-url-input").onkeydown = (e) => {
    if (e.key === "Enter") runUrlParse();
  };
  $("#run-html-parse-btn").onclick = runHtmlParse;
  $("#file-import-input").onchange = (e) => handleLocalFiles(e.target.files);

  const dz = $("#file-dropzone");
  ["dragenter", "dragover"].forEach((ev) =>
    dz.addEventListener(ev, (e) => {
      e.preventDefault();
      dz.classList.add("is-dragover");
    })
  );
  ["dragleave", "drop"].forEach((ev) =>
    dz.addEventListener(ev, (e) => {
      e.preventDefault();
      dz.classList.remove("is-dragover");
    })
  );
  dz.addEventListener("drop", (e) => handleLocalFiles(e.dataTransfer.files));

  // History
  $("#clear-history-btn").onclick = () => {
    state.history = [];
    saveHistory(state.history);
    renderHistory();
    showToast("已清除所有閱讀紀錄");
  };

  // Settings
  $$("#setting-reading-mode .chip").forEach((b) => {
    b.onclick = () => {
      state.settings.defaultReadingMode = b.dataset.value;
      saveSettings(state.settings);
      renderSettings();
    };
  });
  $$("#setting-reader-bg .chip").forEach((b) => {
    b.onclick = () => {
      state.settings.readerBackground = b.dataset.value;
      saveSettings(state.settings);
      renderSettings();
    };
  });
  $$("#setting-theme .chip").forEach((b) => {
    b.onclick = () => {
      applyTheme(b.dataset.value);
      renderSettings();
    };
  });
  $("#setting-prefetch").oninput = (e) => {
    state.settings.prefetchAheadCount = Number(e.target.value);
    $("#setting-prefetch-val").textContent = `${state.settings.prefetchAheadCount} 頁`;
    saveSettings(state.settings);
  };
  $("#setting-enable-proxy").onchange = (e) => {
    state.settings.enableProxy = e.target.checked;
    saveSettings(state.settings);
  };
  $("#setting-fallback-proxy").onchange = (e) => {
    state.settings.fallbackToProxy = e.target.checked;
    saveSettings(state.settings);
  };
  $("#setting-proxy-template").oninput = (e) => {
    state.settings.proxyTemplate = e.target.value.trim();
    if ($("#quick-proxy-input")) $("#quick-proxy-input").value = state.settings.proxyTemplate;
    saveSettings(state.settings);
    refreshProxyStatusPill();
  };
  $("#test-proxy-btn").onclick = async () => {
    await testAndApplyProxy(state.settings.proxyTemplate, $("#proxy-test-status"), false);
  };
  $("#quick-proxy-save-btn")?.addEventListener("click", async () => {
    const inputVal = $("#quick-proxy-input")?.value.trim() || "";
    await testAndApplyProxy(inputVal, $("#quick-proxy-feedback"), true);
  });
  $("#copy-worker-btn")?.addEventListener("click", async () => {
    try {
      const resp = await fetch("./proxy-worker.js");
      if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
      const code = await resp.text();
      await navigator.clipboard.writeText(code);
      showToast("已複製 Cloudflare Worker 程式碼！貼到 Workers Deploy 即可");
    } catch {
      window.open("./proxy-worker.js", "_blank", "noopener");
      showToast("已開啟 proxy-worker.js，請全選複製");
    }
  });
  $("#setting-min-dim").oninput = (e) => {
    state.settings.minImageDimension = Number(e.target.value);
    $("#setting-min-dim-val").textContent = `${state.settings.minImageDimension} px`;
    saveSettings(state.settings);
  };
  $("#setting-exclude-gif").onchange = (e) => {
    state.settings.excludeGifAndSvg = e.target.checked;
    saveSettings(state.settings);
  };
  $("#setting-blocked-keywords").oninput = (e) => {
    state.settings.blockedKeywords = e.target.value
      .split(",")
      .map((x) => x.trim())
      .filter(Boolean);
    saveSettings(state.settings);
  };
  $("#restore-demo-btn").onclick = () => {
    saveComicToShelf(buildDemoComic());
    showToast("已恢復示範漫畫《星港信差》");
    renderBookshelf();
  };
  $("#reset-all-btn").onclick = () => {
    clearAllLocalData();
    state.settings = { ...DEFAULT_SETTINGS };
    state.comics = [buildDemoComic()];
    state.history = [];
    state.recentUrls = [];
    saveComics(state.comics);
    applyTheme(state.settings.theme);
    renderSettings();
    refreshProxyStatusPill();
    renderBookshelf();
    showToast("已重置所有本地資料");
  };

  // Reader HUD controls
  $("#reader-close-btn").onclick = closeReader;
  $("#reader-bg-btn").onclick = () => {
    const order = ["black", "charcoal", "paper"];
    const next = order[(order.indexOf(state.reader.bg) + 1) % order.length];
    state.reader.bg = next;
    state.settings.readerBackground = next;
    saveSettings(state.settings);
    $("#reader-overlay").dataset.bg = next;
  };
  $("#reader-zoom-out-btn").onclick = () => {
    state.reader.zoom = Math.max(0.6, Math.round((state.reader.zoom - 0.15) * 100) / 100);
    syncReaderModeButtons();
    renderReaderStage();
  };
  $("#reader-zoom-in-btn").onclick = () => {
    state.reader.zoom = Math.min(2.2, Math.round((state.reader.zoom + 0.15) * 100) / 100);
    syncReaderModeButtons();
    renderReaderStage();
  };
  $("#reader-fullscreen-btn").onclick = () => {
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    else $("#reader-overlay").requestFullscreen?.().catch(() => {});
  };
  $("#reader-page-slider").oninput = (e) => {
    state.reader.pageIndex = Number(e.target.value);
    renderReaderStage();
    prefetchAround(state.reader.pageIndex);
    recordProgress();
  };
  $("#reader-prev-ch-btn").onclick = () => goAdjacentChapter(false);
  $("#reader-next-ch-btn").onclick = () => goAdjacentChapter(true);
  $$(".hud-mode-btn").forEach((b) => {
    b.onclick = () => {
      state.reader.mode = b.dataset.readerMode;
      state.settings.defaultReadingMode = state.reader.mode;
      saveSettings(state.settings);
      syncReaderModeButtons();
      renderReaderStage();
    };
  });

  // Global image fallback: retry failed remote images once via configured proxy
  document.addEventListener(
    "error",
    (e) => {
      const target = e.target;
      if (!(target instanceof HTMLImageElement)) return;
      if (target.dataset.retried === "1") return;
      const orig = target.dataset.origSrc || target.getAttribute("src") || "";
      const ref = target.dataset.referer || "";
      const fallbackUrl = getFallbackProxyUrl(orig, ref, state.settings);
      if (fallbackUrl && fallbackUrl !== target.src) {
        target.dataset.retried = "1";
        target.src = fallbackUrl;
      }
    },
    true
  );

  // Global keyboard shortcuts when reader is open
  document.addEventListener("keydown", (e) => {
    if (!state.reader.open) return;
    if (e.key === "Escape") closeReader();
    else if (e.key === "ArrowLeft" && state.reader.mode !== "webtoon") {
      stepPage(state.reader.mode === "mangaRtl" ? 1 : -1);
    } else if (e.key === "ArrowRight" && state.reader.mode !== "webtoon") {
      stepPage(state.reader.mode === "mangaRtl" ? -1 : 1);
    } else if (e.key.toLowerCase() === "h") {
      toggleReaderHud();
    } else if (e.key.toLowerCase() === "m") {
      const order = ["webtoon", "mangaRtl", "mangaLtr"];
      const next = order[(order.indexOf(state.reader.mode) + 1) % order.length];
      state.reader.mode = next;
      syncReaderModeButtons();
      renderReaderStage();
    }
  });
}

function refreshProxyStatusPill(override) {
  const pill = $("#proxy-status-pill");
  const quickInput = $("#quick-proxy-input");
  if (quickInput && document.activeElement !== quickInput) {
    quickInput.value = state.settings.proxyTemplate || "";
  }
  if (!pill) return;
  if (override) {
    pill.textContent = override.label;
    pill.className = `proxy-status-pill ${override.cls}`;
    return;
  }
  const hasValid = hasValidProxyTemplate(state.settings.proxyTemplate);
  if (hasValid && state.settings.enableProxy) {
    pill.textContent = "代理已啟用";
    pill.className = "proxy-status-pill is-ok";
  } else if (hasValid) {
    pill.textContent = "備援代理就緒";
    pill.className = "proxy-status-pill is-ok";
  } else {
    pill.textContent = "未啟用代理";
    pill.className = "proxy-status-pill is-warn";
  }
}

async function testAndApplyProxy(rawTemplate, statusEl, autoEnable) {
  const template = String(rawTemplate || "").trim();
  if (!hasValidProxyTemplate(template)) {
    if (statusEl) statusEl.textContent = "範本無效，請包含 https:// 與 {url}";
    refreshProxyStatusPill({ label: "範本無效", cls: "is-err" });
    return;
  }
  state.settings.proxyTemplate = template;
  if (autoEnable) {
    state.settings.enableProxy = true;
    state.settings.fallbackToProxy = true;
  }
  saveSettings(state.settings);
  renderSettings();
  if (statusEl) statusEl.textContent = "測試代理連線中…";

  try {
    const pingUrl = template.includes("?")
      ? template.split("?")[0] + "?ping=1"
      : template.replace(/\/?$/, "/?ping=1");
    const res = await fetch(pingUrl, { cache: "no-store" });
    if (res.ok) {
      const msg = `連線成功（HTTP ${res.status}），已可跨網域抓圖`;
      if (statusEl) statusEl.textContent = msg;
      refreshProxyStatusPill({ label: "代理已連線", cls: "is-ok" });
      showToast("代理連線成功！");
      return;
    }
    const testUrl = buildProxyUrl(template, "https://example.com/", "https://example.com/");
    const fallbackRes = await fetch(testUrl);
    if (statusEl) statusEl.textContent = `代理回應 HTTP ${fallbackRes.status}`;
    refreshProxyStatusPill(
      fallbackRes.ok
        ? { label: "代理已連線", cls: "is-ok" }
        : { label: `HTTP ${fallbackRes.status}`, cls: "is-err" }
    );
  } catch (err) {
    if (statusEl) statusEl.textContent = `連線失敗：${err.message || err}`;
    refreshProxyStatusPill({ label: "連線失敗", cls: "is-err" });
  }
}

async function initAutoProxy() {
  const detected = await detectSameOriginProxy();
  if (detected) {
    state.settings.proxyTemplate = detected.template;
    state.settings.enableProxy = true;
    state.settings.fallbackToProxy = true;
    saveSettings(state.settings);
    renderSettings();
    refreshProxyStatusPill({ label: `已自動連線（${detected.runtime}）`, cls: "is-ok" });
    const fb = $("#quick-proxy-feedback");
    if (fb) fb.textContent = "已偵測同網域 /api/proxy，跨網域抓圖與防盜鏈轉發已自動啟用。";
    return;
  }
  refreshProxyStatusPill();
}

applyTheme(state.settings.theme);
bindEvents();
renderBookshelf();
renderRecentUrls();
renderSettings();
refreshProxyStatusPill();
initAutoProxy();
