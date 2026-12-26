import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/app_settings.dart';
import '../models/comic.dart';
import 'http_image_client.dart';
import 'id_util.dart';

class ImageCacheService {
  final HttpImageClient _httpClient;
  final int maxMemoryBytes;
  final LinkedHashMap<String, Uint8List> _memoryCache = LinkedHashMap();
  final Map<String, Future<Uint8List>> _inFlight = {};
  int _currentMemoryBytes = 0;
  Directory? _diskCacheDir;

  ImageCacheService({
    HttpImageClient? httpClient,
    this.maxMemoryBytes = 48 * 1024 * 1024,
  }) : _httpClient = httpClient ?? HttpImageClient();

  Future<Directory> _ensureDiskCacheDir() async {
    if (_diskCacheDir != null) return _diskCacheDir!;
    final tempDir = await getTemporaryDirectory();
    final dir = Directory(p.join(tempDir.path, 'mangaflow_image_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _diskCacheDir = dir;
    return dir;
  }

  String _cacheKey(String url, String referer) =>
      IdUtil.hashId('$url|$referer');

  Uint8List? getFromMemory(String url, {String referer = ''}) {
    final key = _cacheKey(url, referer);
    final value = _memoryCache.remove(key);
    if (value != null) {
      // Refresh LRU position.
      _memoryCache[key] = value;
    }
    return value;
  }

  void _putInMemory(String key, Uint8List bytes) {
    if (bytes.length > maxMemoryBytes ~/ 2) return;
    final existing = _memoryCache.remove(key);
    if (existing != null) {
      _currentMemoryBytes -= existing.length;
    }
    _memoryCache[key] = bytes;
    _currentMemoryBytes += bytes.length;

    while (_currentMemoryBytes > maxMemoryBytes && _memoryCache.isNotEmpty) {
      final oldestKey = _memoryCache.keys.first;
      final removed = _memoryCache.remove(oldestKey);
      if (removed != null) _currentMemoryBytes -= removed.length;
    }
  }

  Future<Uint8List> loadImageBytes({
    required String imageUrl,
    required String referer,
    required AppSettings settings,
    String? localPath,
    bool forceRefresh = false,
  }) async {
    if (localPath != null && localPath.isNotEmpty && !forceRefresh) {
      final localFile = File(localPath);
      if (await localFile.exists()) {
        return localFile.readAsBytes();
      }
    }

    if (IdUtil.isLocalDemoUrl(imageUrl)) {
      throw const ImageFetchException('找不到內建示範圖片檔案');
    }

    final key = _cacheKey(imageUrl, referer);
    if (!forceRefresh) {
      final memHit = _memoryCache.remove(key);
      if (memHit != null) {
        _memoryCache[key] = memHit;
        return memHit;
      }
    }

    final existingTask = _inFlight[key];
    if (existingTask != null && !forceRefresh) {
      return existingTask;
    }

    final future = _fetchAndCache(
      key: key,
      imageUrl: imageUrl,
      referer: referer,
      settings: settings,
      forceRefresh: forceRefresh,
    );
    _inFlight[key] = future;

    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  Future<Uint8List> _fetchAndCache({
    required String key,
    required String imageUrl,
    required String referer,
    required AppSettings settings,
    required bool forceRefresh,
  }) async {
    final cacheDir = await _ensureDiskCacheDir();
    final diskFile = File(p.join(cacheDir.path, '$key.img'));

    if (!forceRefresh && await diskFile.exists()) {
      final bytes = await diskFile.readAsBytes();
      if (bytes.length >= 12) {
        _putInMemory(key, bytes);
        return bytes;
      }
    }

    final fetched = await _httpClient.fetchImageBytes(
      imageUrl: imageUrl,
      referer: referer,
      settings: settings,
    );
    _putInMemory(key, fetched.bytes);
    try {
      await diskFile.writeAsBytes(fetched.bytes, flush: false);
    } catch (_) {
      // Non-fatal if disk cache write fails.
    }
    return fetched.bytes;
  }

  void prefetchWindow({
    required List<ComicPage> pages,
    required int currentIndex,
    required AppSettings settings,
  }) {
    if (pages.isEmpty) return;
    final ahead = settings.prefetchAheadCount;
    final start = (currentIndex - 1).clamp(0, pages.length - 1);
    final end = (currentIndex + ahead).clamp(0, pages.length - 1);

    for (var i = start; i <= end; i++) {
      final page = pages[i];
      if (page.localPath != null && page.localPath!.isNotEmpty) continue;
      if (IdUtil.isLocalDemoUrl(page.imageUrl)) continue;
      final key = _cacheKey(page.imageUrl, page.referer);
      if (_memoryCache.containsKey(key) || _inFlight.containsKey(key)) continue;

      unawaited(
        loadImageBytes(
          imageUrl: page.imageUrl,
          referer: page.referer,
          settings: settings,
          localPath: page.localPath,
        ).catchError((_) => Uint8List(0)),
      );
    }
  }

  Future<int> getDiskCacheSizeBytes() async {
    try {
      final dir = await _ensureDiskCacheDir();
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<void> clearCache() async {
    _memoryCache.clear();
    _currentMemoryBytes = 0;
    try {
      final dir = await _ensureDiskCacheDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }
}
