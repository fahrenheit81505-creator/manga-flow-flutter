import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_flow/models/app_settings.dart';
import 'package:manga_flow/models/comic.dart';
import 'package:manga_flow/models/reading_history.dart';
import 'package:manga_flow/services/comic_parser.dart';
import 'package:manga_flow/services/http_image_client.dart';
import 'package:manga_flow/services/id_util.dart';

void main() {
  final parser = ComicParser();
  const settings = AppSettings();

  group('IdUtil', () {
    test('normalizes http/https and rejects unsafe schemes', () {
      expect(
        IdUtil.normalizeHttpUrl('example.com/manga/1#top'),
        'https://example.com/manga/1',
      );
      expect(
        IdUtil.normalizeHttpUrl('//cdn.example.com/a.jpg'),
        'https://cdn.example.com/a.jpg',
      );
      expect(IdUtil.normalizeHttpUrl('javascript:alert(1)'), isNull);
      expect(IdUtil.normalizeHttpUrl('file:///etc/passwd'), isNull);
    });

    test('resolves relative URLs cleanly', () {
      expect(
        IdUtil.resolveUrl('https://site.test/book/ch1/index.html', '../imgs/01.jpg'),
        'https://site.test/book/imgs/01.jpg',
      );
      expect(
        IdUtil.resolveUrl('https://site.test/book/', '//img.site.test/02.webp'),
        'https://img.site.test/02.webp',
      );
      expect(
        IdUtil.resolveUrl('https://site.test/', 'data:image/png;base64,abc'),
        isEmpty,
      );
    });
  });

  group('ComicParser', () {
    test('extracts lazy-loaded images, srcset best candidate, noscript and filters junk', () {
      const html = '''
        <html>
          <head>
            <title>海港怪談 第 3 話 - 範例漫畫網</title>
            <meta property="og:description" content="一段發生在迷霧海港的懸疑漫畫故事。" />
            <meta name="author" content="林墨" />
          </head>
          <body>
            <img src="/images/site-logo.png" width="160" height="48" alt="logo" />
            <div class="reader-content">
              <img data-original="/ch3/01.jpg" src="data:image/gif;base64,R0lGODlhAQAB" />
              <img data-src="https://cdn.example.com/ch3/02.webp" />
              <img srcset="/ch3/03-small.jpg 480w, /ch3/03-large.jpg 1200w" />
              <img src="/ch3/tiny-icon.png" width="32" height="32" />
              <img src="/ch3/banner-ads.jpg" />
              <img src="/ch3/loading.gif" />
              <noscript><img src="/ch3/04.png" /></noscript>
              <img src="/ch3/01.jpg" />
            </div>
            <a href="/book/ch2">上一話</a>
            <a href="/book/ch4">下一話</a>
            <a href="/book/">目錄</a>
          </body>
        </html>
      ''';

      final res = parser.parseHtml(
        url: 'https://example.com/book/ch3',
        html: html,
        settings: settings,
      );

      expect(res.title, '海港怪談 第 3 話');
      expect(res.author, '林墨');
      expect(res.pageType, ParsedPageType.chapter);
      expect(res.pages.map((p) => p.imageUrl).toList(), [
        'https://example.com/ch3/01.jpg',
        'https://cdn.example.com/ch3/02.webp',
        'https://example.com/ch3/03-large.jpg',
        'https://example.com/ch3/04.png',
      ]);
      expect(res.prevChapterUrl, 'https://example.com/book/ch2');
      expect(res.nextChapterUrl, 'https://example.com/book/ch4');
      expect(res.catalogUrl, 'https://example.com/book/');
      expect(res.filteredOutCount, greaterThanOrEqualTo(3));
    });

    test('detects catalog chapter list and reverses descending chapter order', () {
      const html = '''
        <html>
          <head>
            <meta property="og:title" content="風之郵便局" />
            <meta property="og:image" content="https://example.com/cover.jpg" />
          </head>
          <body>
            <div class="chapter-list">
              <ul>
                <li><a href="/manga/wind/ch3">第 3 話 遠方的信</a></li>
                <li><a href="/manga/wind/ch2">第 2 話 紅郵筒</a></li>
                <li><a href="/manga/wind/ch1">第 1 話 啟程</a></li>
              </ul>
            </div>
            <footer>
              <a href="/about">關於我們</a>
              <a href="https://other.site/ch9">外站連結</a>
            </footer>
          </body>
        </html>
      ''';

      final res = parser.parseHtml(
        url: 'https://example.com/manga/wind',
        html: html,
        settings: settings,
      );

      expect(res.pageType, ParsedPageType.catalog);
      expect(res.title, '風之郵便局');
      expect(res.coverUrl, 'https://example.com/cover.jpg');
      expect(res.chapters.length, 3);
      expect(res.chapters.first.title, '第 1 話 啟程');
      expect(res.chapters.first.nextChapterUrl, 'https://example.com/manga/wind/ch2');
      expect(res.chapters.last.title, '第 3 話 遠方的信');
      expect(res.chapters.last.prevChapterUrl, 'https://example.com/manga/wind/ch2');
    });

    test('falls back to scanning script-embedded image URLs when DOM has none', () {
      const html = '''
        <html>
          <head><title>Script 圖集</title></head>
          <body>
            <div id="app"></div>
            <script>
              window.__PAGES__ = [
                "https:\\/\\/img.example.com\\/p1.jpg",
                "https:\\/\\/img.example.com\\/p2.webp",
                "https:\\/\\/img.example.com\\/p3.png"
              ];
            </script>
          </body>
        </html>
      ''';

      final res = parser.parseHtml(
        url: 'https://example.com/view/1',
        html: html,
        settings: settings,
      );

      expect(res.pages.length, 3);
      expect(res.pages[0].imageUrl, 'https://img.example.com/p1.jpg');
      expect(res.pages[0].sourceTag, 'script');
    });
  });

  group('HttpImageClient helpers', () {
    final client = HttpImageClient();

    test('builds proxy URL with encoded url and referer placeholders', () {
      final url = client.buildProxyUrl(
        template: 'https://proxy.example.com/img?url={url}&ref={referer}',
        targetUrl: 'https://cdn.site.com/a b.jpg?token=1',
        referer: 'https://site.com/ch/1',
      );
      expect(
        url,
        'https://proxy.example.com/img?url=${Uri.encodeComponent('https://cdn.site.com/a b.jpg?token=1')}&ref=${Uri.encodeComponent('https://site.com/ch/1')}',
      );
    });

    test('detects image magic bytes and rejects HTML disguised as 200', () {
      final jpeg = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
      ]);
      final png = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      ]);
      final html = Uint8List.fromList('<html><body>403</body></html>'.codeUnits);

      expect(
        HttpImageClient.detectImageExtension(jpeg, 'application/octet-stream', 'https://a/b'),
        'jpg',
      );
      expect(
        HttpImageClient.detectImageExtension(png, '', 'https://a/b'),
        'png',
      );
      expect(
        HttpImageClient.detectImageExtension(html, 'text/html', 'https://a/b.jpg'),
        isNull,
      );
    });
  });

  group('Model serialization', () {
    test('round-trips AppSettings, Comic and HistoryEntry JSON', () {
      final updatedSettings = settings.copyWith(
        defaultReadingMode: ReadingMode.mangaRtl,
        prefetchAheadCount: 6,
        enableProxy: true,
        proxyTemplate: 'https://proxy.test/?url={url}',
      );
      final parsedSettings = AppSettings.fromJson(updatedSettings.toJson());
      expect(parsedSettings.defaultReadingMode, ReadingMode.mangaRtl);
      expect(parsedSettings.prefetchAheadCount, 6);
      expect(parsedSettings.enableProxy, isTrue);

      final now = DateTime(2026, 12, 22, 10, 30);
      final comic = Comic(
        id: 'c1',
        title: '測試漫畫',
        sourceUrl: 'https://example.com/c1',
        addedAt: now,
        chapters: const [
          ChapterItem(
            id: 'ch1',
            title: '第 1 話',
            url: 'https://example.com/c1/1',
            order: 0,
            pages: [
              ComicPage(
                index: 0,
                imageUrl: 'https://example.com/c1/1/01.jpg',
                referer: 'https://example.com/c1/1',
              ),
            ],
          ),
        ],
      );
      final parsedComic = Comic.fromJson(comic.toJson());
      expect(parsedComic.title, '測試漫畫');
      expect(parsedComic.chapters.first.pages.first.imageUrl,
          'https://example.com/c1/1/01.jpg');

      final entry = HistoryEntry(
        comicId: 'c1',
        comicTitle: '測試漫畫',
        chapterId: 'ch1',
        chapterTitle: '第 1 話',
        chapterUrl: 'https://example.com/c1/1',
        pageIndex: 2,
        totalPages: 10,
        readAt: now,
      );
      final parsedEntry = HistoryEntry.fromJson(entry.toJson());
      expect(parsedEntry.progress, closeTo(0.3, 0.001));
    });
  });
}
