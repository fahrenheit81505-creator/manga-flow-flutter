import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../models/app_settings.dart';
import '../models/comic.dart';
import '../models/reading_history.dart';
import '../services/comic_parser.dart';
import '../services/demo_comic_service.dart';
import '../services/http_image_client.dart';
import '../services/id_util.dart';
import '../services/image_cache_service.dart';
import '../services/offline_download_service.dart';
import '../services/storage_service.dart';

class AppController extends ChangeNotifier {
  final StorageService storageService;
  final HttpImageClient httpClient;
  final ComicParser parser;
  final ImageCacheService imageCache;
  final OfflineDownloadService offlineService;
  final DemoComicService demoService;

  bool _initialized = false;
  bool get initialized => _initialized;

  List<Comic> _comics = [];
  List<Comic> get comics => List.unmodifiable(_comics);

  List<HistoryEntry> _history = [];
  List<HistoryEntry> get history => List.unmodifiable(_history);

  List<String> _recentUrls = [];
  List<String> get recentUrls => List.unmodifiable(_recentUrls);

  AppSettings _settings = const AppSettings();
  AppSettings get settings => _settings;

  final Map<String, DownloadProgress> _activeDownloads = {};
  Map<String, DownloadProgress> get activeDownloads =>
      Map.unmodifiable(_activeDownloads);

  int _diskCacheBytes = 0;
  int get diskCacheBytes => _diskCacheBytes;

  int _offlineBytes = 0;
  int get offlineBytes => _offlineBytes;

  AppController({
    StorageService? storageService,
    HttpImageClient? httpClient,
    ComicParser? parser,
    ImageCacheService? imageCache,
    OfflineDownloadService? offlineService,
    DemoComicService? demoService,
  })  : storageService = storageService ?? StorageService(),
        httpClient = httpClient ?? HttpImageClient(),
        parser = parser ?? ComicParser(),
        imageCache = imageCache ?? ImageCacheService(),
        offlineService = offlineService ?? OfflineDownloadService(),
        demoService = demoService ?? DemoComicService();

  Future<void> init({bool seedDemo = true, bool checkStorage = true}) async {
    await storageService.init();
    _settings = await storageService.loadSettings();
    _comics = await storageService.loadComics();
    _history = await storageService.loadHistory();
    _recentUrls = await storageService.loadRecentUrls();

    if (seedDemo && _comics.isEmpty) {
      await restoreDemoComic(notify: false);
    }

    if (checkStorage) {
      await refreshStorageUsage(notify: false);
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> restoreDemoComic({bool notify = true}) async {
    try {
      final demo = await demoService.ensureDemoComic();
      final idx = _comics.indexWhere((c) => c.id == demo.id);
      if (idx >= 0) {
        _comics[idx] = demo.copyWith(
          lastReadChapterId: _comics[idx].lastReadChapterId,
          lastReadPage: _comics[idx].lastReadPage,
          lastReadTotalPages: _comics[idx].lastReadTotalPages,
          lastReadAt: _comics[idx].lastReadAt,
        );
      } else {
        _comics.insert(0, demo);
      }
      await storageService.saveComics(_comics);
      if (notify) notifyListeners();
    } catch (_) {
      // Skip demo seeding gracefully in unit tests without platform path_provider.
    }
  }

  Comic? findComicById(String id) {
    for (final c in _comics) {
      if (c.id == id) return c;
    }
    return null;
  }

  DownloadProgress? downloadProgressFor(String comicId, String chapterId) {
    return _activeDownloads['$comicId::$chapterId'];
  }

  Future<void> updateSettings(AppSettings updated) async {
    _settings = updated;
    await storageService.saveSettings(_settings);
    notifyListeners();
  }

  Future<ParseResult> parseUrl(
    String rawUrl, {
    ParseMode mode = ParseMode.auto,
    String? referer,
  }) async {
    final result = await parser.fetchAndParse(
      rawUrl: rawUrl,
      settings: _settings,
      mode: mode,
      referer: referer,
    );
    await _recordRecentUrl(result.url);
    return result;
  }

  Future<void> _recordRecentUrl(String url) async {
    _recentUrls.remove(url);
    _recentUrls.insert(0, url);
    if (_recentUrls.length > 12) {
      _recentUrls = _recentUrls.take(12).toList();
    }
    await storageService.saveRecentUrls(_recentUrls);
    notifyListeners();
  }

  Comic buildComicFromParseResult(ParseResult result) {
    final now = DateTime.now();
    final comicId = IdUtil.hashId(result.url);
    final List<ChapterItem> chapters;

    if (result.pageType == ParsedPageType.catalog &&
        result.chapters.isNotEmpty) {
      chapters = result.chapters;
    } else if (result.pageType == ParsedPageType.mixed &&
        result.chapters.isNotEmpty) {
      chapters = result.chapters;
    } else {
      final singleChapter = ChapterItem(
        id: IdUtil.hashId(result.url),
        title: result.title.isEmpty ? '第 1 話' : result.title,
        url: result.url,
        order: 0,
        pages: result.pages,
        prevChapterUrl: result.prevChapterUrl,
        nextChapterUrl: result.nextChapterUrl,
        catalogUrl: result.catalogUrl,
        fetchedAt: now,
      );
      chapters = [singleChapter];
    }

    return Comic(
      id: comicId,
      title: result.title.isEmpty ? '未命名漫畫' : result.title,
      sourceUrl: result.url,
      coverUrl: result.coverUrl,
      author: result.author,
      description: result.description,
      chapters: chapters,
      isBookmarked: true,
      addedAt: now,
      updatedAt: now,
    );
  }

  Future<Comic> saveComicToBookshelf(Comic comic) async {
    final existingIdx = _comics.indexWhere((c) => c.id == comic.id);
    if (existingIdx >= 0) {
      final existing = _comics[existingIdx];
      final mergedChapters = _mergeChapters(existing.chapters, comic.chapters);
      final updated = existing.copyWith(
        title: comic.title.isNotEmpty ? comic.title : existing.title,
        coverUrl: comic.coverUrl.isNotEmpty ? comic.coverUrl : existing.coverUrl,
        author: comic.author.isNotEmpty ? comic.author : existing.author,
        description: comic.description.isNotEmpty
            ? comic.description
            : existing.description,
        chapters: mergedChapters,
        isBookmarked: true,
        updatedAt: DateTime.now(),
      );
      _comics[existingIdx] = updated;
      await storageService.saveComics(_comics);
      notifyListeners();
      return updated;
    } else {
      _comics.insert(0, comic);
      await storageService.saveComics(_comics);
      notifyListeners();
      return comic;
    }
  }

  List<ChapterItem> _mergeChapters(
    List<ChapterItem> existing,
    List<ChapterItem> incoming,
  ) {
    final existingById = {for (final ch in existing) ch.id: ch};
    final result = <ChapterItem>[];
    final seen = <String>{};

    for (final ch in incoming) {
      seen.add(ch.id);
      final old = existingById[ch.id];
      if (old != null) {
        result.add(
          ch.copyWith(
            pages: ch.pages.isNotEmpty ? ch.pages : old.pages,
            isDownloaded: old.isDownloaded,
            downloadedBytes: old.downloadedBytes,
            prevChapterUrl: ch.prevChapterUrl ?? old.prevChapterUrl,
            nextChapterUrl: ch.nextChapterUrl ?? old.nextChapterUrl,
            catalogUrl: ch.catalogUrl ?? old.catalogUrl,
            fetchedAt: ch.fetchedAt ?? old.fetchedAt,
          ),
        );
      } else {
        result.add(ch);
      }
    }

    for (final old in existing) {
      if (!seen.contains(old.id)) result.add(old);
    }
    return result;
  }

  Future<void> removeComic(String comicId) async {
    final comic = findComicById(comicId);
    if (comic != null) {
      for (final ch in comic.chapters) {
        if (!comic.isDemo) {
          await offlineService.deleteChapterOffline(comic.id, ch.id);
        }
      }
    }
    _comics.removeWhere((c) => c.id == comicId);
    await storageService.saveComics(_comics);
    await refreshStorageUsage(notify: false);
    notifyListeners();
  }

  Future<Comic> refreshComicFromSource(String comicId) async {
    final comic = findComicById(comicId);
    if (comic == null) throw const ImageFetchException('找不到作品');
    if (comic.isDemo) return comic;

    final result = await parseUrl(comic.sourceUrl);
    final fresh = buildComicFromParseResult(result);
    return saveComicToBookshelf(fresh.copyWith(id: comic.id));
  }

  Future<ChapterItem> ensureChapterLoaded({
    required Comic comic,
    required ChapterItem chapter,
    bool forceRefetch = false,
  }) async {
    if (!forceRefetch && chapter.pages.isNotEmpty) {
      return chapter;
    }
    if (comic.isDemo) {
      return chapter;
    }

    final parsed = await parser.fetchAndParse(
      rawUrl: chapter.url,
      settings: _settings,
      mode: ParseMode.imagesOnly,
      referer: chapter.catalogUrl ?? comic.sourceUrl,
    );

    final updatedChapter = chapter.copyWith(
      title: chapter.title.isNotEmpty ? chapter.title : parsed.title,
      pages: parsed.pages,
      prevChapterUrl: parsed.prevChapterUrl ?? chapter.prevChapterUrl,
      nextChapterUrl: parsed.nextChapterUrl ?? chapter.nextChapterUrl,
      catalogUrl: parsed.catalogUrl ?? chapter.catalogUrl,
      fetchedAt: DateTime.now(),
    );

    await _replaceChapterInComic(comic.id, updatedChapter);
    return updatedChapter;
  }

  Future<ChapterItem?> resolveAdjacentChapter({
    required Comic comic,
    required ChapterItem currentChapter,
    required bool isNext,
  }) async {
    final currentIndex =
        comic.chapters.indexWhere((c) => c.id == currentChapter.id);
    if (currentIndex >= 0) {
      final targetIndex = isNext ? currentIndex + 1 : currentIndex - 1;
      if (targetIndex >= 0 && targetIndex < comic.chapters.length) {
        return ensureChapterLoaded(
          comic: comic,
          chapter: comic.chapters[targetIndex],
        );
      }
    }

    final targetUrl =
        isNext ? currentChapter.nextChapterUrl : currentChapter.prevChapterUrl;
    if (targetUrl == null || targetUrl.isEmpty) return null;
    if (IdUtil.isLocalDemoUrl(targetUrl)) return null;

    final existingByUrl = comic.chapters.cast<ChapterItem?>().firstWhere(
          (c) => c?.url == targetUrl,
          orElse: () => null,
        );
    if (existingByUrl != null) {
      return ensureChapterLoaded(comic: comic, chapter: existingByUrl);
    }

    final parsed = await parser.fetchAndParse(
      rawUrl: targetUrl,
      settings: _settings,
      mode: ParseMode.imagesOnly,
      referer: currentChapter.url,
    );

    final newChapter = ChapterItem(
      id: IdUtil.hashId(parsed.url),
      title: parsed.title.isNotEmpty
          ? parsed.title
          : (isNext ? '下一話' : '上一話'),
      url: parsed.url,
      order: isNext ? comic.chapters.length : 0,
      pages: parsed.pages,
      prevChapterUrl: parsed.prevChapterUrl ??
          (isNext ? currentChapter.url : null),
      nextChapterUrl: parsed.nextChapterUrl ??
          (!isNext ? currentChapter.url : null),
      catalogUrl: parsed.catalogUrl ?? currentChapter.catalogUrl,
      fetchedAt: DateTime.now(),
    );

    final comicIdx = _comics.indexWhere((c) => c.id == comic.id);
    if (comicIdx >= 0) {
      final updatedChapters = List<ChapterItem>.from(_comics[comicIdx].chapters);
      if (isNext) {
        updatedChapters.add(newChapter);
      } else {
        updatedChapters.insert(0, newChapter);
      }
      _comics[comicIdx] = _comics[comicIdx].copyWith(
        chapters: List.generate(
          updatedChapters.length,
          (i) => updatedChapters[i].copyWith(order: i),
        ),
        updatedAt: DateTime.now(),
      );
      await storageService.saveComics(_comics);
      notifyListeners();
    }

    return newChapter;
  }

  Future<void> _replaceChapterInComic(
    String comicId,
    ChapterItem updatedChapter,
  ) async {
    final comicIdx = _comics.indexWhere((c) => c.id == comicId);
    if (comicIdx < 0) return;
    final chapters = List<ChapterItem>.from(_comics[comicIdx].chapters);
    final chIdx = chapters.indexWhere((c) => c.id == updatedChapter.id);
    if (chIdx >= 0) {
      chapters[chIdx] = updatedChapter;
    } else {
      chapters.add(updatedChapter);
    }
    _comics[comicIdx] = _comics[comicIdx].copyWith(chapters: chapters);
    await storageService.saveComics(_comics);
    notifyListeners();
  }

  Future<void> recordReadingProgress({
    required Comic comic,
    required ChapterItem chapter,
    required int pageIndex,
    required int totalPages,
  }) async {
    final now = DateTime.now();
    final safeTotal = totalPages < 0 ? 0 : totalPages;
    final safePage =
        safeTotal == 0 ? 0 : pageIndex.clamp(0, safeTotal - 1);

    final comicIdx = _comics.indexWhere((c) => c.id == comic.id);
    if (comicIdx >= 0) {
      _comics[comicIdx] = _comics[comicIdx].copyWith(
        lastReadChapterId: chapter.id,
        lastReadPage: safePage,
        lastReadTotalPages: safeTotal,
        lastReadAt: now,
      );
      await storageService.saveComics(_comics);
    }

    _history.removeWhere((e) => e.comicId == comic.id);
    _history.insert(
      0,
      HistoryEntry(
        comicId: comic.id,
        comicTitle: comic.title,
        coverUrl: comic.coverUrl,
        localCoverPath: comic.localCoverPath,
        chapterId: chapter.id,
        chapterTitle: chapter.title,
        chapterUrl: chapter.url,
        pageIndex: safePage,
        totalPages: safeTotal,
        readAt: now,
      ),
    );
    await storageService.saveHistory(_history);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _history.clear();
    await storageService.saveHistory(_history);
    notifyListeners();
  }

  Future<void> removeHistoryEntry(String comicId) async {
    _history.removeWhere((e) => e.comicId == comicId);
    await storageService.saveHistory(_history);
    notifyListeners();
  }

  Future<ChapterItem> downloadChapterOffline({
    required Comic comic,
    required ChapterItem chapter,
  }) async {
    final loaded = await ensureChapterLoaded(comic: comic, chapter: chapter);
    final key = '${comic.id}::${chapter.id}';
    _activeDownloads[key] = DownloadProgress(
      comicId: comic.id,
      chapterId: chapter.id,
      completed: 0,
      total: loaded.pages.length,
    );
    notifyListeners();

    try {
      final downloaded = await offlineService.downloadChapter(
        comic: comic,
        chapter: loaded,
        settings: _settings,
        onProgress: (progress) {
          _activeDownloads[key] = progress;
          notifyListeners();
        },
      );
      await _replaceChapterInComic(comic.id, downloaded);
      await refreshStorageUsage(notify: false);
      return downloaded;
    } finally {
      _activeDownloads.remove(key);
      notifyListeners();
    }
  }

  void cancelChapterDownload(String comicId, String chapterId) {
    offlineService.cancelDownload(comicId, chapterId);
  }

  Future<void> deleteChapterOffline({
    required Comic comic,
    required ChapterItem chapter,
  }) async {
    if (comic.isDemo) return;
    await offlineService.deleteChapterOffline(comic.id, chapter.id);
    final updated = chapter.copyWith(
      pages: chapter.pages
          .map((p) => ComicPage(
                index: p.index,
                imageUrl: p.imageUrl,
                referer: p.referer,
                widthHint: p.widthHint,
                heightHint: p.heightHint,
                sourceTag: p.sourceTag,
              ))
          .toList(),
      isDownloaded: false,
      downloadedBytes: 0,
    );
    await _replaceChapterInComic(comic.id, updated);
    await refreshStorageUsage();
  }

  Future<File> exportChapterCbz({
    required Comic comic,
    required ChapterItem chapter,
  }) async {
    final loaded = await ensureChapterLoaded(comic: comic, chapter: chapter);
    final file = await offlineService.exportChapterToCbz(
      comic: comic,
      chapter: loaded,
      settings: _settings,
    );
    await refreshStorageUsage();
    return file;
  }

  Future<void> refreshStorageUsage({bool notify = true}) async {
    _diskCacheBytes = await imageCache.getDiskCacheSizeBytes();
    _offlineBytes = await offlineService.getOfflineStorageBytes();
    if (notify) notifyListeners();
  }

  Future<void> clearImageCache() async {
    await imageCache.clearCache();
    await refreshStorageUsage();
  }

  Future<void> clearCbzExports() async {
    await offlineService.clearAllExports();
    await refreshStorageUsage();
  }

  @override
  void dispose() {
    httpClient.dispose();
    super.dispose();
  }
}
