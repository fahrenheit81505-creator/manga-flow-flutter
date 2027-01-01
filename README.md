# 漫流 MangaFlow — Flutter 漫畫瀏覽與自動抓圖 App

使用 **Flutter (Dart)** 開發的跨平台（Android & iOS）漫畫瀏覽器。使用者貼上漫畫網址後，App 會自動解析頁面圖片或章節目錄，並支援條漫直向／日漫翻頁雙模式閱讀、防盜鏈 Referer／代理轉發、圖片滑動預載、閱讀進度記憶以及離線 CBZ 打包下載。

## 核心功能

- **通用網頁抓圖引擎 ([`comic_parser.dart`](lib/services/comic_parser.dart))**
  - 自動擷取 `<img>` 懶載入屬性（`data-original`、`data-lazy-src`、`data-src`、`data-url`、`data-echo`、`srcset` 最大解析度選圖）、`<picture><source>`、`<noscript>`、`background-image` 以及 Script / JSON 內嵌圖片網址備援掃描。
  - 自動解析相對路徑與 `//` 協定相對網址、依 DOM 順序去重。
  - 智慧過濾雜圖（最小寬高門檻、排除 `.svg`/`.gif`、自訂廣告/圖示關鍵字黑名單）。
  - 自動辨識「作品目錄頁」、「單話閱讀頁」、「混合頁」與「單張圖片直連」，並提供手動強制抓圖／強制目錄切換。
- **自動章節列表與上下話連續閱讀**
  - 透過連結群聚評分辨識章節列表，並自動將倒序章節整理為正序。
  - 自動偵測 `rel="prev"` / `rel="next"`、`上一話`、`下一話`、`目錄` 連結，閱讀結束可一鍵無縫切換章節。
- **防盜鏈 Referer、預載與自訂代理 ([`http_image_client.dart`](lib/services/http_image_client.dart) & [`image_cache_service.dart`](lib/services/image_cache_service.dart))**
  - 原生請求自動帶入 `Referer`、`Origin` 與可切換的行動版／桌面版／自訂 `User-Agent`，並內建「直連＋Referer → 無 Referer → 備援代理」自動降級重試。
  - 支援自訂代理 URL 範本（`{url}`、`{encodedUrl}`、`{referer}`）與即時連線測試。
  - 雙層快取（記憶體 LRU + 磁碟暫存）搭配滑動視窗預載（可設定向後預載 1–8 頁），並以檔頭 magic bytes 驗證圖片避免快取到錯誤 HTML 頁。
- **雙模式沉浸式閱讀器 ([`reader_screen.dart`](lib/screens/reader_screen.dart))**
  - 條漫直向捲動（Webtoon）＋日漫翻頁（右→左 RTL / 左→右 LTR）即時切換。
  - 雙指縮放、點擊分區翻頁／喚出工具列、頁碼滑桿、純黑／深灰／暖紙三種背景。
- **書架收藏、歷史紀錄與離線 CBZ 下載 ([`offline_download_service.dart`](lib/services/offline_download_service.dart))**
  - 本機儲存書架、搜尋與已離線篩選、網格／列表切換、閱讀進度自動記憶與一鍵續讀。
  - 單話或全本批次離線下載（含進度條與取消功能）、離線空間統計、快取一鍵清理。
  - 支援打包匯出標準 `.cbz`（內含 `ComicInfo.xml`）並透過系統分享選單保存。
- **內建離線示範漫畫《星港信差》**
  - 首次啟動自動在本機繪製產生 2 話共 8 頁示範漫畫 PNG，無需連網即可完整體驗閱讀器與 CBZ 打包功能。

## 專案結構

```text
lib/
├── main.dart                          # App 入口與動態主題切換
├── theme/app_theme.dart               # Material 3 淺色／深色編輯風主題
├── models/
│   ├── app_settings.dart              # 閱讀、預載、防盜鏈/代理、過濾設定
│   ├── comic.dart                     # 作品、章節、頁面與解析結果模型
│   └── reading_history.dart           # 閱讀歷史紀錄模型
├── services/
│   ├── id_util.dart                   # Hash ID、網址正規化與檔名清理
│   ├── storage_service.dart           # SharedPreferences 持久化
│   ├── http_image_client.dart         # 防盜鏈 Header、代理轉發與 Magic Bytes 驗證
│   ├── comic_parser.dart              # HTML5 通用抓圖與章節群聚辨識引擎
│   ├── image_cache_service.dart       # 記憶體 LRU + 磁碟快取與滑動預載器
│   ├── offline_download_service.dart  # 離線下載佇列與 CBZ 壓縮匯出
│   └── demo_comic_service.dart        # 本機 Canvas 產生離線示範漫畫
├── state/app_controller.dart          # 核心狀態管理
├── screens/
│   ├── home_shell.dart                # 底部 4 分頁主框架
│   ├── bookshelf_screen.dart          # 書架與繼續閱讀
│   ├── import_screen.dart             # 貼上網址、解析預覽與紀錄
│   ├── comic_detail_screen.dart       # 作品詳情、章節管理、離線下載與 CBZ
│   ├── reader_screen.dart             # 雙模式沉浸式閱讀器
│   ├── history_screen.dart            # 閱讀歷史
│   └── settings_screen.dart           # 閱讀、預載、代理、過濾與空間設定
└── widgets/
    ├── manga_image_view.dart          # 離線/快取/重試智慧圖片元件
    └── comic_cover_card.dart          # 書架封面卡片
```

## 開發與驗證指令

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
# iOS（需 macOS + Xcode；無憑證時可加 --no-codesign）
flutter build ios --release --no-codesign
```

## iOS 版本建置與安裝

本專案提供 GitHub Actions macOS 雲端建置工作流程 ([`ios.yml`](.github/workflows/ios.yml))，每次推送程式碼至 `main` 或手動觸發 Workflow 時，會自動產出 **`manga-flow-ios-unsigned-ipa`** Artifact（內含 `MangaFlow-unsigned.ipa`）。

- **未簽署 IPA 側載安裝（免費 Apple ID 適用）**：下載 `MangaFlow-unsigned.ipa` 後，可使用 **Sideloadly**、**AltStore** 或 **SideStore** 簽署安裝至 iPhone / iPad（免費帳號每 7 天需續簽一次）。
- **Xcode 直接安裝**：於 macOS 開啟 `ios/Runner.xcworkspace`，在 `Signing & Capabilities` 選擇您的 Team 與 Bundle ID（預設 `com.mangaflow.mangaFlow`），接上實機即可安裝。
- **檔案 App 互通**：已開啟 `UIFileSharingEnabled` 與 `LSSupportsOpeningDocumentsInPlace`，匯出的 `.cbz` 檔與離線章節可直接從 iOS「檔案」App 的「漫流 MangaFlow」資料夾存取。
- **送審提醒**：為支援部分仍使用 HTTP 的使用者自訂漫畫網址，`Info.plist` 目前啟用 `NSAllowsArbitraryLoads = true`；若未來上架 App Store，審核時可能需要說明理由或改為僅允許 HTTPS。

## 網頁版閱讀器（GitHub Pages）

線上網址：**[https://fahrenheit81505-creator.github.io/manga-flow-flutter/](https://fahrenheit81505-creator.github.io/manga-flow-flutter/)**

- 零相依性純前端 SPA（[`web-reader/`](web-reader/)），由 [`pages.yml`](.github/workflows/pages.yml) 自動部署至 GitHub Pages。
- 支援網址抓圖（含自訂 CORS 代理範本）、貼上 HTML 原始碼解析、本地拖曳 `.cbz` / `.zip` / 圖片閱讀（透過瀏覽器原生 `DecompressionStream` 解壓）、雙模式閱讀器（條漫直向／日漫右→左／左→右）、書架收藏、閱讀紀錄、淺色／深色主題，以及一鍵打包匯出 CBZ。
- 若需在網頁版突破跨網域 CORS / 防盜鏈 Referer 限制，提供三種現成方案（均內建 SSRF 防護、自動 Referer 預設與 403 無 Referer 備援重試）：
  1. **Vercel 一鍵部署（最推薦，免設定）**：[`vercel.json`](vercel.json) + [`api/proxy.js`](api/proxy.js) 讓前端與 `/api/proxy` 同網域部署，網站開啟後會自動偵測並啟用。
  2. **Cloudflare Worker（免費 10 萬次／日）**：貼上 [`web-reader/proxy-worker.js`](web-reader/proxy-worker.js) 或執行 `npx wrangler deploy`（設定檔 [`web-reader/wrangler.toml`](web-reader/wrangler.toml)）。
  3. **本機 Node.js 代理**：下載並執行 `node web-reader/local-proxy.mjs`，瀏覽器打開 `http://127.0.0.1:8787` 即可免雲端跨網域抓圖。

> **說明**：本 App 僅解析使用者主動輸入且可公開存取的網頁內容，不提供繞過驗證碼、登入牆或付費機制之功能。
