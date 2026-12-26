import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/app_settings.dart';
import '../models/comic.dart';
import 'http_image_client.dart';
import 'id_util.dart';

class DownloadProgress {
  final String comicId;
  final String chapterId;
  final int completed;
  final int total;
  final int failed;
  final bool isCancelled;

  const DownloadProgress({
    required this.comicId,
    required this.chapterId,
    required this.completed,
    required this.total,
    this.failed = 0,
    this.isCancelled = false,
  });

  double get ratio => total <= 0 ? 0 : (completed / total).clamp(0.0, 1.0);
}

class OfflineDownloadService {
  final HttpImageClient _httpClient;
  final Set<String> _cancelledChapterKeys = {};

  OfflineDownloadService({HttpImageClient? httpClient})
      : _httpClient = httpClient ?? HttpImageClient();

  String _chapterKey(String comicId, String chapterId) => '$comicId::$chapterId';

  void cancelDownload(String comicId, String chapterId) {
    _cancelledChapterKeys.add(_chapterKey(comicId, chapterId));
  }

  Future<Directory> _offlineRootDir() async {
    final docDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docDir.path, 'offline_chapters'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _exportRootDir() async {
    final docDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docDir.path, 'cbz_exports'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<ChapterItem> downloadChapter({
    required Comic comic,
    required ChapterItem chapter,
    required AppSettings settings,
    required void Function(DownloadProgress progress) onProgress,
  }) async {
    final key = _chapterKey(comic.id, chapter.id);
    _cancelledChapterKeys.remove(key);

    if (chapter.pages.isEmpty) {
      throw const ImageFetchException('這個章節尚未抓到任何圖片，請先開啟章節解析');
    }

    final root = await _offlineRootDir();
    final chapterDir = Directory(
      p.join(root.path, IdUtil.sanitizeFileName(comic.id),
          IdUtil.sanitizeFileName(chapter.id)),
    );
    if (!await chapterDir.exists()) {
      await chapterDir.create(recursive: true);
    }

    final updatedPages = <ComicPage>[];
    var totalBytes = 0;
    var failedCount = 0;

    for (var i = 0; i < chapter.pages.length; i++) {
      if (_cancelledChapterKeys.contains(key)) {
        _cancelledChapterKeys.remove(key);
        onProgress(DownloadProgress(
          comicId: comic.id,
          chapterId: chapter.id,
          completed: i,
          total: chapter.pages.length,
          failed: failedCount,
          isCancelled: true,
        ));
        throw const ImageFetchException('已取消下載');
      }

      final page = chapter.pages[i];
      String? savedPath = page.localPath;

      if (savedPath != null && await File(savedPath).exists()) {
        totalBytes += await File(savedPath).length();
        updatedPages.add(page);
      } else if (IdUtil.isLocalDemoUrl(page.imageUrl)) {
        // Demo images already live locally.
        updatedPages.add(page);
      } else {
        try {
          final fetched = await _httpClient.fetchImageBytes(
            imageUrl: page.imageUrl,
            referer: page.referer.isEmpty ? chapter.url : page.referer,
            settings: settings,
          );
          final paddedIndex = (i + 1).toString().padLeft(4, '0');
          final targetFile =
              File(p.join(chapterDir.path, '$paddedIndex.${fetched.extension}'));
          await targetFile.writeAsBytes(fetched.bytes, flush: true);
          savedPath = targetFile.path;
          totalBytes += fetched.bytes.length;
          updatedPages.add(page.copyWith(localPath: savedPath));
        } catch (_) {
          failedCount++;
          updatedPages.add(page);
        }
      }

      onProgress(DownloadProgress(
        comicId: comic.id,
        chapterId: chapter.id,
        completed: i + 1,
        total: chapter.pages.length,
        failed: failedCount,
      ));
    }

    final allDownloaded = failedCount == 0 && updatedPages.isNotEmpty;
    return chapter.copyWith(
      pages: updatedPages,
      isDownloaded: allDownloaded,
      downloadedBytes: totalBytes,
    );
  }

  Future<void> deleteChapterOffline(String comicId, String chapterId) async {
    final root = await _offlineRootDir();
    final chapterDir = Directory(
      p.join(root.path, IdUtil.sanitizeFileName(comicId),
          IdUtil.sanitizeFileName(chapterId)),
    );
    if (await chapterDir.exists()) {
      await chapterDir.delete(recursive: true);
    }
  }

  Future<File> exportChapterToCbz({
    required Comic comic,
    required ChapterItem chapter,
    required AppSettings settings,
  }) async {
    if (chapter.pages.isEmpty) {
      throw const ImageFetchException('章節沒有可打包的圖片');
    }

    final archive = Archive();
    var addedFiles = 0;

    for (var i = 0; i < chapter.pages.length; i++) {
      final page = chapter.pages[i];
      Uint8List? bytes;
      var ext = 'jpg';

      if (page.localPath != null && await File(page.localPath!).exists()) {
        final f = File(page.localPath!);
        bytes = await f.readAsBytes();
        final fileExt = p.extension(f.path).replaceFirst('.', '').toLowerCase();
        if (fileExt.isNotEmpty) ext = fileExt;
      } else if (!IdUtil.isLocalDemoUrl(page.imageUrl)) {
        final fetched = await _httpClient.fetchImageBytes(
          imageUrl: page.imageUrl,
          referer: page.referer.isEmpty ? chapter.url : page.referer,
          settings: settings,
        );
        bytes = fetched.bytes;
        ext = fetched.extension;
      }

      if (bytes != null && bytes.isNotEmpty) {
        final entryName = '${(i + 1).toString().padLeft(4, '0')}.$ext';
        archive.addFile(ArchiveFile.bytes(entryName, bytes));
        addedFiles++;
      }
    }

    if (addedFiles == 0) {
      throw const ImageFetchException('無法取得任何有效圖片，CBZ 打包失敗');
    }

    // Add a lightweight ComicInfo.xml for compatibility with desktop/mobile comic readers.
    final comicInfoXml = '''<?xml version="1.0" encoding="utf-8"?>
<ComicInfo>
  <Series>${_escapeXml(comic.title)}</Series>
  <Title>${_escapeXml(chapter.title)}</Title>
  <Writer>${_escapeXml(comic.author)}</Writer>
  <PageCount>$addedFiles</PageCount>
  <Web>${_escapeXml(chapter.url)}</Web>
</ComicInfo>''';
    archive.addFile(
      ArchiveFile.bytes('ComicInfo.xml', comicInfoXml.codeUnits),
    );

    final encoded = ZipEncoder().encode(archive);

    final exportDir = await _exportRootDir();
    final fileName =
        '${IdUtil.sanitizeFileName(comic.title)} - ${IdUtil.sanitizeFileName(chapter.title)}.cbz';
    final outFile = File(p.join(exportDir.path, fileName));
    await outFile.writeAsBytes(encoded, flush: true);
    return outFile;
  }

  String _escapeXml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  Future<int> getOfflineStorageBytes() async {
    try {
      final root = await _offlineRootDir();
      final exports = await _exportRootDir();
      return (await _dirSize(root)) + (await _dirSize(exports));
    } catch (_) {
      return 0;
    }
  }

  Future<int> _dirSize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  Future<void> clearAllExports() async {
    final exports = await _exportRootDir();
    if (await exports.exists()) {
      await exports.delete(recursive: true);
      await exports.create(recursive: true);
    }
  }
}
