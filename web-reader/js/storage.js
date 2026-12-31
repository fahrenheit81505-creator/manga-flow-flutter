export const DEFAULT_SETTINGS = {
  defaultReadingMode: "webtoon",
  readerBackground: "black",
  theme: "light",
  prefetchAheadCount: 4,
  enableProxy: false,
  fallbackToProxy: true,
  proxyTemplate: "",
  minImageDimension: 180,
  excludeGifAndSvg: true,
  blockedKeywords: [
    "logo",
    "icon",
    "favicon",
    "avatar",
    "banner",
    "button",
    "loading",
    "spinner",
    "placeholder",
    "badge",
    "emoji",
    "ads",
    "advert",
    "pixel",
    "tracking",
    "analytics",
  ],
};

const KEYS = {
  comics: "mangaflow_web_comics_v1",
  history: "mangaflow_web_history_v1",
  recentUrls: "mangaflow_web_recent_urls_v1",
  settings: "mangaflow_web_settings_v1",
};

function safeRead(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return fallback;
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

function safeWrite(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch {
    // Ignore quota errors cleanly.
  }
}

export function loadSettings() {
  const saved = safeRead(KEYS.settings, {});
  return { ...DEFAULT_SETTINGS, ...saved };
}

export function saveSettings(settings) {
  safeWrite(KEYS.settings, settings);
}

export function loadComics() {
  return safeRead(KEYS.comics, []);
}

export function saveComics(comics) {
  // Never try to serialize large ephemeral blob URLs across reloads.
  const persistable = comics.filter((c) => !c.isEphemeral);
  safeWrite(KEYS.comics, persistable);
}

export function loadHistory() {
  return safeRead(KEYS.history, []);
}

export function saveHistory(history) {
  safeWrite(KEYS.history, history.slice(0, 80));
}

export function loadRecentUrls() {
  return safeRead(KEYS.recentUrls, []);
}

export function saveRecentUrls(urls) {
  safeWrite(KEYS.recentUrls, urls.slice(0, 12));
}

export function clearAllLocalData() {
  Object.values(KEYS).forEach((k) => {
    try {
      localStorage.removeItem(k);
    } catch {
      // Ignore.
    }
  });
}
