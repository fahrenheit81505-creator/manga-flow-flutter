import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import '../models/app_settings.dart';
import '../models/comic.dart';
import 'http_image_client.dart';
import 'id_util.dart';

class ComicParser {
  final HttpImageClient _httpClient;

  ComicParser({HttpImageClient? httpClient})
      : _httpClient = httpClient ?? HttpImageClient();

  static final RegExp _directImageExtRegex = RegExp(
    r'\.(jpe?g|png|webp|avif|bmp|gif)(\?.*)?$',
    caseSensitive: false,
  );

  static final RegExp _cssUrlRegex = RegExp(
    r'''url\(\s*['"]?([^'")]+)['"]?\s*\)''',
    caseSensitive: false,
  );

  static final RegExp _scriptImageUrlRegex = RegExp(
    r'''https?://[^\s"'<>\\)]+?\.(?:jpe?g|png|webp|avif)(?:\?[^\s"'<>\\)]*)?''',
    caseSensitive: false,
  );

  static final RegExp _chapterTextRegex = RegExp(
    r'(第\s*[\d一二三四五六七八九十百千零〇.]+\s*[話话回章卷集部篇]|'
    r'\b(ch(apter)?|ep(isode)?|vol(ume)?|part)\s*\.?\s*#?\d+|'
    r'\b\d+(\.\d+)?\s*[話话回章]|'
    r'序章|楔子|番外|特別篇|特别篇|最終話|最终话|完結|完结|'
    r'^\s*#?\d{1,4}(\.\d+)?\s*$)',
    caseSensitive: false,
  );

  static final RegExp _chapterHrefRegex = RegExp(
    r'/(chapter|chap|ch|ep|episode|read|viewer|comic|manga|vol)/?[-_a-z0-9]*\d',
    caseSensitive: false,
  );

  static final RegExp _prevRegex = RegExp(
    r'(上一[話话章回頁页篇]|前一[話话章回]|prev(ious)?\s*(ch(apter)?|ep(isode)?|page)?|older|<<|‹|←)',
    caseSensitive: false,
  );

  static final RegExp _nextRegex = RegExp(
    r'(下一[話话章回頁页篇]|後一[話话章回]|next\s*(ch(apter)?|ep(isode)?|page)?|newer|>>|›|→)',
    caseSensitive: false,
  );

  static final RegExp _catalogRegex = RegExp(
    r'(目錄|目录|章節列表|章节列表|全部章節|全部章节|回到列表|返回目錄|chapters?|all chapters|table of contents|toc|index)',
    caseSensitive: false,
  );

  static final RegExp _firstNumberRegex = RegExp(r'(\d+(?:\.\d+)?)');

  Future<ParseResult> fetchAndParse({
    required String rawUrl,
    required AppSettings settings,
    ParseMode mode = ParseMode.auto,
    String? referer,
  }) async {
    final normalized = IdUtil.normalizeHttpUrl(rawUrl);
    if (normalized == null) {
      throw const ImageFetchException('請輸入有效的 http:// 或 https:// 網址');
    }

    if (_looksLikeDirectImageUrl(normalized) &&
        !normalized.toLowerCase().contains('.html')) {
      final response = await _httpClient.fetchPageHtml(
        rawUrl: normalized,
        settings: settings,
        referer: referer,
      );
      if (response.isDirectImage) {
        return _buildDirectImageResult(response.finalUrl);
      }
      return parseHtml(
        url: response.finalUrl,
        html: response.body,
        settings: settings,
        mode: mode,
      );
    }

    final response = await _httpClient.fetchPageHtml(
      rawUrl: normalized,
      settings: settings,
      referer: referer,
    );

    if (response.isDirectImage) {
      return _buildDirectImageResult(response.finalUrl);
    }

    return parseHtml(
      url: response.finalUrl,
      html: response.body,
      settings: settings,
      mode: mode,
    );
  }

  ParseResult _buildDirectImageResult(String url) {
    final uri = Uri.tryParse(url);
    final fileName = (uri != null && uri.pathSegments.isNotEmpty)
        ? uri.pathSegments.last
        : '單張圖片';
    return ParseResult(
      url: url,
      title: fileName,
      coverUrl: url,
      pageType: ParsedPageType.directImage,
      pages: [
        ComicPage(
          index: 0,
          imageUrl: url,
          referer: IdUtil.originOf(url),
          sourceTag: 'direct',
        ),
      ],
      diagnostics: const ['偵測為直接圖片連結'],
    );
  }

  ParseResult parseHtml({
    required String url,
    required String html,
    required AppSettings settings,
    ParseMode mode = ParseMode.auto,
  }) {
    final doc = html_parser.parse(html);
    final diagnostics = <String>[];

    final title = _extractTitle(doc, url);
    final description = _extractDescription(doc);
    final author = _extractAuthor(doc);

    final navLinks = _extractNavigationLinks(doc, url);
    final chapters = _extractChapters(doc, url, navLinks.prevUrl, navLinks.nextUrl);
    final imageOutcome = _extractImages(doc, url, settings);
    final pages = imageOutcome.pages;

    final coverUrl = _extractCoverUrl(doc, url, pages);

    final ParsedPageType pageType;
    switch (mode) {
      case ParseMode.imagesOnly:
        pageType = ParsedPageType.chapter;
        diagnostics.add('使用者強制以抓圖模式解析');
      case ParseMode.chaptersOnly:
        pageType = ParsedPageType.catalog;
        diagnostics.add('使用者強制以目錄模式解析');
      case ParseMode.auto:
        final hasSubstantialPages = pages.length >= 3;
        final hasSubstantialChapters = chapters.length >= 3;
        if (hasSubstantialChapters && !hasSubstantialPages) {
          pageType = ParsedPageType.catalog;
        } else if (hasSubstantialPages && !hasSubstantialChapters) {
          pageType = ParsedPageType.chapter;
        } else if (hasSubstantialChapters && hasSubstantialPages) {
          // If prev/next links exist, this is almost certainly a chapter reader page with a sidebar chapter list.
          if (navLinks.prevUrl != null || navLinks.nextUrl != null) {
            pageType = ParsedPageType.chapter;
          } else {
            pageType = ParsedPageType.mixed;
          }
        } else if (chapters.isNotEmpty) {
          pageType = ParsedPageType.catalog;
        } else {
          pageType = ParsedPageType.chapter;
        }
    }

    diagnostics.add('擷取圖片 ${pages.length} 張（已過濾 ${imageOutcome.filteredCount} 張雜圖/小圖）');
    if (chapters.isNotEmpty) {
      diagnostics.add('辨識章節連結 ${chapters.length} 話');
    }
    if (navLinks.prevUrl != null || navLinks.nextUrl != null) {
      final parts = <String>[
        if (navLinks.prevUrl != null) '上一話',
        if (navLinks.nextUrl != null) '下一話',
      ];
      diagnostics.add('偵測換話連結：${parts.join('、')}');
    }
    if (imageOutcome.usedScriptFallback) {
      diagnostics.add('已啟用 Script / JSON 內嵌圖片網址掃描');
    }

    return ParseResult(
      url: url,
      title: title,
      coverUrl: coverUrl,
      author: author,
      description: description,
      pageType: pageType,
      pages: pages,
      chapters: chapters,
      prevChapterUrl: navLinks.prevUrl,
      nextChapterUrl: navLinks.nextUrl,
      catalogUrl: navLinks.catalogUrl,
      filteredOutCount: imageOutcome.filteredCount,
      diagnostics: diagnostics,
    );
  }

  String _extractTitle(dom.Document doc, String url) {
    final candidates = [
      _metaContent(doc, 'property', 'og:title'),
      _metaContent(doc, 'name', 'twitter:title'),
      doc.querySelector('h1')?.text.trim() ?? '',
      doc.querySelector('title')?.text.trim() ?? '',
    ];

    for (final raw in candidates) {
      final cleaned = _cleanTitle(raw);
      if (cleaned.isNotEmpty) return cleaned;
    }

    final uri = Uri.tryParse(url);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.last;
    }
    return uri?.host ?? '未命名漫畫';
  }

  String _cleanTitle(String raw) {
    var title = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title.isEmpty) return '';
    // Split common site-name suffixes only if the leading part stays meaningful.
    for (final sep in [' | ', ' - ', ' — ', ' _ ']) {
      final idx = title.lastIndexOf(sep);
      if (idx >= 4) {
        title = title.substring(0, idx).trim();
        break;
      }
    }
    return title;
  }

  String _extractDescription(dom.Document doc) {
    final candidates = [
      _metaContent(doc, 'property', 'og:description'),
      _metaContent(doc, 'name', 'description'),
      doc.querySelector('.summary, .description, .synopsis, .intro')?.text.trim() ?? '',
    ];
    for (final text in candidates) {
      final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleaned.length >= 6) {
        return cleaned.length > 360 ? '${cleaned.substring(0, 360)}…' : cleaned;
      }
    }
    return '';
  }

  String _extractAuthor(dom.Document doc) {
    final metaAuthor = _metaContent(doc, 'name', 'author');
    if (metaAuthor.isNotEmpty) return metaAuthor.trim();

    final authorEl = doc.querySelector('.author, [rel="author"], .artist');
    if (authorEl != null) {
      final text = authorEl.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty && text.length <= 40) return text;
    }

    final bodyText = doc.body?.text ?? '';
    final match = RegExp(r'(?:作者|Author)\s*[:：]\s*([^\n\r|/]{1,30})')
        .firstMatch(bodyText);
    if (match != null) {
      return match.group(1)?.trim() ?? '';
    }
    return '';
  }

  String _extractCoverUrl(
    dom.Document doc,
    String baseUrl,
    List<ComicPage> pages,
  ) {
    final ogImage = _metaContent(doc, 'property', 'og:image');
    if (ogImage.isNotEmpty) {
      final resolved = IdUtil.resolveUrl(baseUrl, ogImage);
      if (resolved.isNotEmpty) return resolved;
    }
    final coverEl = doc.querySelector(
      '.cover img, .comic-cover img, .manga-cover img, .poster img, .thumb img',
    );
    if (coverEl != null) {
      final raw = _pickBestImageUrlFromElement(coverEl);
      final resolved = IdUtil.resolveUrl(baseUrl, raw);
      if (resolved.isNotEmpty) return resolved;
    }
    if (pages.isNotEmpty) return pages.first.imageUrl;
    return '';
  }

  _ImageExtractionOutcome _extractImages(
    dom.Document doc,
    String baseUrl,
    AppSettings settings,
  ) {
    // Prefer dedicated manga reader container if it has >= 2 valid images.
    final containerSelectors = [
      '#reader img, #reader source',
      '.reader img, .reader-content img, .reading-content img',
      '.chapter-content img, .chapter-images img, .comic-content img',
      '.webtoon img, .viewer img, .pages img, .page-list img',
      'article img, main img',
    ];

    List<dom.Element> chosenElements = const [];
    for (final selector in containerSelectors) {
      final matches = doc.querySelectorAll(selector);
      if (matches.length >= 2) {
        chosenElements = matches;
        break;
      }
    }

    final rootElements = chosenElements.isNotEmpty
        ? chosenElements
        : doc.querySelectorAll('picture source, img, [style*="background-image"]');

    final seen = <String>{};
    final pages = <ComicPage>[];
    var filteredCount = 0;

    void tryAddCandidate({
      required String rawUrl,
      required String sourceTag,
      String metaHint = '',
      int? widthHint,
      int? heightHint,
    }) {
      final resolved = IdUtil.resolveUrl(baseUrl, rawUrl);
      if (resolved.isEmpty) return;

      if (_shouldFilterOut(
        url: resolved,
        metaHint: metaHint,
        widthHint: widthHint,
        heightHint: heightHint,
        settings: settings,
      )) {
        filteredCount++;
        return;
      }

      if (seen.add(resolved)) {
        pages.add(ComicPage(
          index: pages.length,
          imageUrl: resolved,
          referer: baseUrl,
          widthHint: widthHint,
          heightHint: heightHint,
          sourceTag: sourceTag,
        ));
      }
    }

    for (final el in rootElements) {
      final tag = el.localName?.toLowerCase() ?? 'img';
      final widthHint = _parseDimension(el.attributes['width']) ??
          _parseDimension(el.attributes['data-width']);
      final heightHint = _parseDimension(el.attributes['height']) ??
          _parseDimension(el.attributes['data-height']);
      final metaHint = [
        el.attributes['alt'] ?? '',
        el.attributes['class'] ?? '',
        el.attributes['id'] ?? '',
      ].join(' ').toLowerCase();

      if (tag == 'source') {
        final raw = _pickBestFromSrcset(
              el.attributes['data-srcset'] ?? el.attributes['srcset'] ?? '',
            ) ??
            el.attributes['src'] ??
            '';
        tryAddCandidate(
          rawUrl: raw,
          sourceTag: 'source',
          metaHint: metaHint,
          widthHint: widthHint,
          heightHint: heightHint,
        );
      } else if (tag == 'img') {
        final picked = _pickBestImageUrlFromElement(el);
        tryAddCandidate(
          rawUrl: picked,
          sourceTag: _detectImageSourceTag(el),
          metaHint: metaHint,
          widthHint: widthHint,
          heightHint: heightHint,
        );
      }

      final style = el.attributes['style'] ?? '';
      if (style.contains('background-image')) {
        for (final m in _cssUrlRegex.allMatches(style)) {
          tryAddCandidate(
            rawUrl: m.group(1) ?? '',
            sourceTag: 'css-bg',
            metaHint: metaHint,
            widthHint: widthHint,
            heightHint: heightHint,
          );
        }
      }
    }

    // Parse <noscript> tags which often store real lazy-loaded <img> nodes.
    for (final noscript in doc.querySelectorAll('noscript')) {
      final inner = noscript.innerHtml.trim();
      if (!inner.contains('<img')) continue;
      final subDoc = html_parser.parseFragment(inner);
      for (final img in subDoc.querySelectorAll('img')) {
        tryAddCandidate(
          rawUrl: _pickBestImageUrlFromElement(img),
          sourceTag: 'noscript',
          metaHint:
              '${img.attributes['alt'] ?? ''} ${img.attributes['class'] ?? ''}'
                  .toLowerCase(),
          widthHint: _parseDimension(img.attributes['width']),
          heightHint: _parseDimension(img.attributes['height']),
        );
      }
    }

    // If DOM yielded very few images, scan <script> tags for embedded comic image URLs.
    var usedScriptFallback = false;
    if (pages.length < 2) {
      final scripts = doc.querySelectorAll('script');
      for (final script in scripts) {
        final text = script.text.replaceAll(r'\/', '/');
        if (text.length < 20) continue;
        for (final m in _scriptImageUrlRegex.allMatches(text)) {
          final raw = m.group(0) ?? '';
          if (raw.isEmpty) continue;
          final before = pages.length;
          tryAddCandidate(rawUrl: raw, sourceTag: 'script');
          if (pages.length > before) usedScriptFallback = true;
        }
      }
    }

    return _ImageExtractionOutcome(
      pages: pages,
      filteredCount: filteredCount,
      usedScriptFallback: usedScriptFallback,
    );
  }

  String _detectImageSourceTag(dom.Element el) {
    const lazyAttrs = [
      'data-original',
      'data-lazy-src',
      'data-src',
      'data-url',
      'data-echo',
      'data-actualsrc',
      'data-ks-lazyload',
      'data-hi-res-src',
      'data-srcset',
    ];
    for (final attr in lazyAttrs) {
      final value = (el.attributes[attr] ?? '').trim();
      if (value.isNotEmpty) return attr;
    }
    if ((el.attributes['srcset'] ?? '').trim().isNotEmpty) return 'srcset';
    return 'img';
  }

  String _pickBestImageUrlFromElement(dom.Element el) {
    const attrs = [
      'data-original',
      'data-hi-res-src',
      'data-actualsrc',
      'data-lazy-src',
      'data-src',
      'data-url',
      'data-echo',
      'data-ks-lazyload',
      'data-img',
    ];
    for (final attr in attrs) {
      final val = (el.attributes[attr] ?? '').trim();
      if (val.isNotEmpty && !val.startsWith('data:')) {
        return val;
      }
    }

    final dataSrcset = (el.attributes['data-srcset'] ?? '').trim();
    if (dataSrcset.isNotEmpty) {
      final best = _pickBestFromSrcset(dataSrcset);
      if (best != null && best.isNotEmpty) return best;
    }

    final srcset = (el.attributes['srcset'] ?? '').trim();
    if (srcset.isNotEmpty) {
      final best = _pickBestFromSrcset(srcset);
      if (best != null && best.isNotEmpty) return best;
    }

    return (el.attributes['src'] ?? '').trim();
  }

  String? _pickBestFromSrcset(String srcset) {
    final trimmed = srcset.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(',');
    String? bestUrl;
    double bestScore = -1;

    for (final part in parts) {
      final tokens = part.trim().split(RegExp(r'\s+'));
      if (tokens.isEmpty || tokens.first.isEmpty) continue;
      final url = tokens.first;
      double score = 1;
      if (tokens.length >= 2) {
        final descriptor = tokens[1].toLowerCase();
        final numVal =
            double.tryParse(descriptor.replaceAll(RegExp(r'[^0-9.]'), ''));
        if (numVal != null) {
          score = descriptor.endsWith('x') ? numVal * 1000 : numVal;
        }
      }
      if (score >= bestScore) {
        bestScore = score;
        bestUrl = url;
      }
    }
    return bestUrl;
  }

  bool _shouldFilterOut({
    required String url,
    required String metaHint,
    required int? widthHint,
    required int? heightHint,
    required AppSettings settings,
  }) {
    final lowerUrl = url.toLowerCase();
    final pathOnly = Uri.tryParse(lowerUrl)?.path ?? lowerUrl;

    if (settings.excludeGifAndSvg &&
        (pathOnly.endsWith('.svg') || pathOnly.endsWith('.gif'))) {
      return true;
    }

    if (pathOnly.endsWith('.ico') || pathOnly.endsWith('.css') || pathOnly.endsWith('.js')) {
      return true;
    }

    if (widthHint != null && widthHint > 0 && widthHint < settings.minImageDimension) {
      return true;
    }
    if (heightHint != null &&
        heightHint > 0 &&
        heightHint < settings.minImageDimension) {
      return true;
    }

    for (final keyword in settings.blockedKeywords) {
      final k = keyword.trim().toLowerCase();
      if (k.isEmpty) continue;
      if (lowerUrl.contains(k) || metaHint.contains(k)) {
        return true;
      }
    }

    return false;
  }

  _NavLinks _extractNavigationLinks(dom.Document doc, String baseUrl) {
    String? prevUrl;
    String? nextUrl;
    String? catalogUrl;

    // Check <link rel="prev|next"> first.
    final relPrev = doc.querySelector('link[rel="prev"]')?.attributes['href'];
    final relNext = doc.querySelector('link[rel="next"]')?.attributes['href'];
    if (relPrev != null) {
      final resolved = IdUtil.resolveUrl(baseUrl, relPrev);
      if (resolved.isNotEmpty && resolved != baseUrl) prevUrl = resolved;
    }
    if (relNext != null) {
      final resolved = IdUtil.resolveUrl(baseUrl, relNext);
      if (resolved.isNotEmpty && resolved != baseUrl) nextUrl = resolved;
    }

    for (final a in doc.querySelectorAll('a[href]')) {
      final href = a.attributes['href'] ?? '';
      final resolved = IdUtil.resolveUrl(baseUrl, href);
      if (resolved.isEmpty || resolved == baseUrl) continue;

      final combined = [
        a.text.trim(),
        a.attributes['title'] ?? '',
        a.attributes['aria-label'] ?? '',
        a.attributes['rel'] ?? '',
        a.attributes['class'] ?? '',
      ].join(' ').trim();

      if (prevUrl == null && _prevRegex.hasMatch(combined)) {
        if (!combined.contains('上一頁') && !combined.toLowerCase().contains('prev page')) {
          prevUrl = resolved;
        }
      }
      if (nextUrl == null && _nextRegex.hasMatch(combined)) {
        if (!combined.contains('下一頁') && !combined.toLowerCase().contains('next page')) {
          nextUrl = resolved;
        }
      }
      if (catalogUrl == null && _catalogRegex.hasMatch(combined)) {
        catalogUrl = resolved;
      }
    }

    // Secondary pass allowing 上一頁 / 下一頁 if no chapter-specific prev/next was found.
    if (prevUrl == null || nextUrl == null) {
      for (final a in doc.querySelectorAll('a[href]')) {
        final resolved = IdUtil.resolveUrl(baseUrl, a.attributes['href'] ?? '');
        if (resolved.isEmpty || resolved == baseUrl) continue;
        final text = a.text.trim();
        if (prevUrl == null && _prevRegex.hasMatch(text)) {
          prevUrl = resolved;
        }
        if (nextUrl == null && _nextRegex.hasMatch(text)) {
          nextUrl = resolved;
        }
      }
    }

    return _NavLinks(
      prevUrl: prevUrl,
      nextUrl: nextUrl,
      catalogUrl: catalogUrl,
    );
  }

  List<ChapterItem> _extractChapters(
    dom.Document doc,
    String baseUrl,
    String? prevUrl,
    String? nextUrl,
  ) {
    final baseHost = Uri.tryParse(baseUrl)?.host.toLowerCase() ?? '';
    final clusterScores = <dom.Element, _ChapterCluster>{};

    for (final a in doc.querySelectorAll('a[href]')) {
      final resolved = IdUtil.resolveUrl(baseUrl, a.attributes['href'] ?? '');
      if (resolved.isEmpty || resolved == baseUrl) continue;
      if (_looksLikeDirectImageUrl(resolved)) continue;

      final linkUri = Uri.tryParse(resolved);
      if (linkUri == null) continue;
      if (baseHost.isNotEmpty && linkUri.host.toLowerCase() != baseHost) {
        continue;
      }

      final text = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty || text.length > 80) continue;

      final matchesPattern =
          _chapterTextRegex.hasMatch(text) || _chapterHrefRegex.hasMatch(resolved);
      if (!matchesPattern) continue;

      final container = _findNearestChapterContainer(a);
      if (container == null) continue;

      final cluster = clusterScores.putIfAbsent(
        container,
        () => _ChapterCluster(container: container),
      );

      if (cluster.seenUrls.add(resolved)) {
        final isLikelyChapterText = _chapterTextRegex.hasMatch(text);
        cluster.items.add(
          _RawChapterLink(
            title: text,
            url: resolved,
            scoreBonus: isLikelyChapterText ? 2 : 1,
          ),
        );
      }
    }

    if (clusterScores.isEmpty) {
      return const [];
    }

    final ranked = clusterScores.values.toList()
      ..sort((a, b) => b.totalScore.compareTo(a.totalScore));

    final best = ranked.first;
    if (best.items.length < 2) {
      return const [];
    }

    final chapters = <ChapterItem>[];
    for (var i = 0; i < best.items.length; i++) {
      final raw = best.items[i];
      chapters.add(
        ChapterItem(
          id: IdUtil.hashId(raw.url),
          title: raw.title,
          url: raw.url,
          order: i,
          prevChapterUrl: i > 0 ? best.items[i - 1].url : null,
          nextChapterUrl:
              i < best.items.length - 1 ? best.items[i + 1].url : null,
          catalogUrl: baseUrl,
        ),
      );
    }

    // If chapters appear to be listed newest-first, detect via numeric order and preserve explicit flag?
    // Keep natural ascending order when all items have distinct chapter numbers.
    final numericPairs = chapters
        .map((c) => _firstNumberRegex.firstMatch(c.title)?.group(1))
        .toList();
    if (numericPairs.every((n) => n != null)) {
      final parsedNums = numericPairs.map((n) => double.parse(n!)).toList();
      final isDescending = parsedNums.length >= 2 &&
          parsedNums.first > parsedNums.last;
      if (isDescending) {
        final reversed = chapters.reversed.toList();
        return List.generate(reversed.length, (i) {
          final ch = reversed[i];
          return ch.copyWith(
            order: i,
            prevChapterUrl: i > 0 ? reversed[i - 1].url : null,
            nextChapterUrl:
                i < reversed.length - 1 ? reversed[i + 1].url : null,
          );
        });
      }
    }

    return chapters;
  }

  dom.Element? _findNearestChapterContainer(dom.Element anchor) {
    dom.Element? current = anchor.parent;
    var depth = 0;
    while (current != null && depth < 4) {
      final tag = current.localName?.toLowerCase() ?? '';
      if (tag == 'ul' ||
          tag == 'ol' ||
          tag == 'nav' ||
          tag == 'tbody' ||
          tag == 'section' ||
          tag == 'div') {
        if (current.querySelectorAll('a[href]').length >= 2) {
          return current;
        }
      }
      current = current.parent;
      depth++;
    }
    return anchor.parent;
  }

  String _metaContent(dom.Document doc, String attr, String value) {
    final el = doc.querySelector('meta[$attr="$value"]');
    return (el?.attributes['content'] ?? '').trim();
  }

  int? _parseDimension(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.toLowerCase().replaceAll('px', '').trim();
    return int.tryParse(cleaned);
  }

  bool _looksLikeDirectImageUrl(String url) {
    return _directImageExtRegex.hasMatch(url);
  }
}

class _ImageExtractionOutcome {
  final List<ComicPage> pages;
  final int filteredCount;
  final bool usedScriptFallback;

  const _ImageExtractionOutcome({
    required this.pages,
    required this.filteredCount,
    required this.usedScriptFallback,
  });
}

class _NavLinks {
  final String? prevUrl;
  final String? nextUrl;
  final String? catalogUrl;

  const _NavLinks({
    this.prevUrl,
    this.nextUrl,
    this.catalogUrl,
  });
}

class _RawChapterLink {
  final String title;
  final String url;
  final int scoreBonus;

  const _RawChapterLink({
    required this.title,
    required this.url,
    required this.scoreBonus,
  });
}

class _ChapterCluster {
  final dom.Element container;
  final Set<String> seenUrls = {};
  final List<_RawChapterLink> items = [];

  _ChapterCluster({required this.container});

  int get totalScore {
    var score = items.fold<int>(0, (acc, e) => acc + e.scoreBonus);
    final attrs =
        '${container.attributes['id'] ?? ''} ${container.attributes['class'] ?? ''}'
            .toLowerCase();
    if (attrs.contains('chapter') ||
        attrs.contains('episode') ||
        attrs.contains('comic-list') ||
        attrs.contains('toc') ||
        attrs.contains('list')) {
      score += 10;
    }
    if (attrs.contains('footer') || attrs.contains('breadcrumb')) {
      score -= 10;
    }
    return score;
  }
}
