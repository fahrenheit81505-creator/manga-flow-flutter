import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/comic.dart';
import '../services/id_util.dart';
import '../state/app_controller.dart';
import '../widgets/manga_image_view.dart';
import 'reader_screen.dart';

class ComicDetailScreen extends StatefulWidget {
  final AppController controller;
  final String comicId;

  const ComicDetailScreen({
    super.key,
    required this.controller,
    required this.comicId,
  });

  @override
  State<ComicDetailScreen> createState() => _ComicDetailScreenState();
}

class _ComicDetailScreenState extends State<ComicDetailScreen> {
  bool _descending = false;
  bool _refreshing = false;
  bool _batchDownloading = false;
  String _chapterQuery = '';

  Future<void> _refreshSource(Comic comic) async {
    setState(() => _refreshing = true);
    try {
      await widget.controller.refreshComicFromSource(comic.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已從來源網址更新章節資訊')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('更新失敗：$e')),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _downloadChapter(Comic comic, ChapterItem chapter) async {
    try {
      final updated = await widget.controller.downloadChapterOffline(
        comic: comic,
        chapter: chapter,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isDownloaded
                ? '已離線下載「${chapter.title}」（${IdUtil.formatBytes(updated.downloadedBytes)}）'
                : '部分圖片下載失敗，可稍後重試',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _downloadAll(Comic comic) async {
    if (_batchDownloading) return;
    setState(() => _batchDownloading = true);
    try {
      for (final ch in comic.chapters) {
        if (!mounted) break;
        if (ch.isDownloaded) continue;
        await widget.controller.downloadChapterOffline(
          comic: comic,
          chapter: ch,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('批次離線下載完成')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('批次下載中斷：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _batchDownloading = false);
    }
  }

  Future<void> _exportCbz(Comic comic, ChapterItem chapter) async {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在打包「${chapter.title}」為 CBZ…')),
    );
    try {
      final file = await widget.controller.exportChapterCbz(
        comic: comic,
        chapter: chapter,
      );
      if (!mounted) return;
      final sizeText = IdUtil.formatBytes(await file.length());
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      final origin = box != null && box.hasSize
          ? (box.localToGlobal(Offset.zero) & box.size)
          : const Rect.fromLTWH(0, 0, 100, 100);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: '${comic.title} - ${chapter.title} ($sizeText)',
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('匯出 CBZ 失敗：$e')),
      );
    }
  }

  void _openReader(Comic comic, ChapterItem chapter, {int startPage = 0}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          controller: widget.controller,
          comicId: comic.id,
          initialChapter: chapter,
          initialPage: startPage,
        ),
      ),
    );
  }

  Future<void> _openInBrowser(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final comic = widget.controller.findComicById(widget.comicId);
        if (comic == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('作品詳情')),
            body: const Center(child: Text('找不到此作品')),
          );
        }

        final cs = Theme.of(context).colorScheme;
        var chapters = comic.chapters.where((ch) {
          if (_chapterQuery.trim().isEmpty) return true;
          return ch.title
              .toLowerCase()
              .contains(_chapterQuery.trim().toLowerCase());
        }).toList();
        if (_descending) {
          chapters = chapters.reversed.toList();
        }

        final resumeChapter = comic.findChapterById(comic.lastReadChapterId) ??
            (comic.chapters.isNotEmpty ? comic.chapters.first : null);
        final hasResume =
            comic.lastReadChapterId != null && comic.lastReadTotalPages > 0;

        return Scaffold(
          appBar: AppBar(
            title: Text(comic.title, maxLines: 1),
            actions: [
              if (!comic.isDemo)
                IconButton(
                  tooltip: '從來源重新抓取目錄',
                  icon: _refreshing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  onPressed: _refreshing ? null : () => _refreshSource(comic),
                ),
              if (!comic.isDemo)
                IconButton(
                  tooltip: '在瀏覽器開啟來源網址',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () => _openInBrowser(comic.sourceUrl),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 112,
                      height: 156,
                      child: MangaImageView(
                        controller: widget.controller,
                        imageUrl: comic.coverUrl,
                        referer: comic.sourceUrl,
                        localPath: comic.localCoverPath,
                        fit: BoxFit.cover,
                        compactPlaceholder: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          comic.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                          ),
                        ),
                        if (comic.author.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            comic.author,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _InfoPill(label: comic.sourceHost),
                            _InfoPill(label: '${comic.chapters.length} 話'),
                            if (comic.downloadedChapterCount > 0)
                              _InfoPill(
                                label: '已離線 ${comic.downloadedChapterCount}',
                                color: const Color(0xFF16A34A),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: resumeChapter == null
                                    ? null
                                    : () => _openReader(
                                          comic,
                                          resumeChapter,
                                          startPage: hasResume &&
                                                  comic.lastReadChapterId ==
                                                      resumeChapter.id
                                              ? comic.lastReadPage
                                              : 0,
                                        ),
                                icon: const Icon(Icons.menu_book),
                                label: Text(hasResume ? '繼續閱讀' : '開始閱讀'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (comic.description.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  comic.description,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: cs.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Text(
                    '章節列表 (${comic.chapters.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (!comic.isDemo && comic.chapters.isNotEmpty)
                    TextButton.icon(
                      onPressed:
                          _batchDownloading ? null : () => _downloadAll(comic),
                      icon: const Icon(Icons.download_for_offline_outlined,
                          size: 18),
                      label: Text(_batchDownloading ? '下載中…' : '全本離線'),
                    ),
                  IconButton(
                    tooltip: _descending ? '切換正序' : '切換倒序',
                    icon: Icon(
                      _descending ? Icons.arrow_downward : Icons.arrow_upward,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _descending = !_descending),
                  ),
                ],
              ),
              if (comic.chapters.length >= 8) ...[
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _chapterQuery = v),
                  decoration: const InputDecoration(
                    hintText: '搜尋章節…',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              ...chapters.map((chapter) {
                final progress = widget.controller
                    .downloadProgressFor(comic.id, chapter.id);
                final isLastRead = comic.lastReadChapterId == chapter.id;

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: isLastRead
                      ? cs.primaryContainer.withValues(alpha: 0.28)
                      : null,
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(
                          chapter.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight:
                                isLastRead ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          progress != null
                              ? '下載中 ${progress.completed}/${progress.total}'
                              : [
                                  if (chapter.pages.isNotEmpty)
                                    '${chapter.pages.length} 頁',
                                  if (chapter.isDownloaded)
                                    '已離線 ${IdUtil.formatBytes(chapter.downloadedBytes)}',
                                  if (isLastRead) '上次讀到',
                                ].join(' · ').ifEmpty('點擊自動抓圖閱讀'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        onTap: () => _openReader(
                          comic,
                          chapter,
                          startPage: isLastRead ? comic.lastReadPage : 0,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (progress != null)
                              IconButton(
                                tooltip: '取消下載',
                                icon: const Icon(Icons.close, size: 20),
                                onPressed: () =>
                                    widget.controller.cancelChapterDownload(
                                  comic.id,
                                  chapter.id,
                                ),
                              )
                            else if (!comic.isDemo && !chapter.isDownloaded)
                              IconButton(
                                tooltip: '離線下載此話',
                                icon: const Icon(Icons.download_outlined,
                                    size: 20),
                                onPressed: () =>
                                    _downloadChapter(comic, chapter),
                              )
                            else if (chapter.isDownloaded)
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Icon(
                                  Icons.offline_pin,
                                  color: Color(0xFF16A34A),
                                  size: 20,
                                ),
                              ),
                            PopupMenuButton<String>(
                              onSelected: (value) async {
                                if (value == 'cbz') {
                                  await _exportCbz(comic, chapter);
                                } else if (value == 'delete_offline') {
                                  await widget.controller.deleteChapterOffline(
                                    comic: comic,
                                    chapter: chapter,
                                  );
                                } else if (value == 'browser') {
                                  await _openInBrowser(chapter.url);
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'cbz',
                                  child: ListTile(
                                    dense: true,
                                    leading: Icon(Icons.folder_zip_outlined),
                                    title: Text('打包匯出 CBZ'),
                                  ),
                                ),
                                if (!comic.isDemo && chapter.isDownloaded)
                                  const PopupMenuItem(
                                    value: 'delete_offline',
                                    child: ListTile(
                                      dense: true,
                                      leading: Icon(Icons.delete_outline),
                                      title: Text('刪除本話離線檔'),
                                    ),
                                  ),
                                if (!comic.isDemo)
                                  const PopupMenuItem(
                                    value: 'browser',
                                    child: ListTile(
                                      dense: true,
                                      leading: Icon(Icons.open_in_new),
                                      title: Text('瀏覽器開啟'),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (progress != null)
                        LinearProgressIndicator(
                          value: progress.ratio,
                          minHeight: 3,
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class _InfoPill extends StatelessWidget {
  final String label;
  final Color? color;

  const _InfoPill({required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = color ?? cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: tint,
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
