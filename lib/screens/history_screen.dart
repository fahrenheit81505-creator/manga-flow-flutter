import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/comic.dart';
import '../models/reading_history.dart';
import '../state/app_controller.dart';
import '../widgets/manga_image_view.dart';
import 'comic_detail_screen.dart';
import 'reader_screen.dart';

class HistoryScreen extends StatelessWidget {
  final AppController controller;

  const HistoryScreen({super.key, required this.controller});

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清除閱讀紀錄'),
        content: const Text('這將清除所有閱讀歷史紀錄，但不會刪除書架收藏與離線下載檔案。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearHistory();
    }
  }

  void _resumeEntry(BuildContext context, HistoryEntry entry) {
    final comic = controller.findComicById(entry.comicId);
    if (comic != null) {
      final chapter = comic.findChapterById(entry.chapterId) ??
          ChapterItem(
            id: entry.chapterId,
            title: entry.chapterTitle,
            url: entry.chapterUrl,
            order: 0,
          );
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            controller: controller,
            comicId: comic.id,
            initialChapter: chapter,
            initialPage: entry.pageIndex,
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('該作品已從書架移除，請重新匯入網址')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('MM/dd HH:mm');

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final history = controller.history;

        return Scaffold(
          appBar: AppBar(
            title: const Text('閱讀紀錄'),
            actions: [
              if (history.isNotEmpty)
                IconButton(
                  tooltip: '清除所有紀錄',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: () => _confirmClear(context),
                ),
            ],
          ),
          body: history.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.history,
                          size: 52,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          '尚無閱讀紀錄',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '開始閱讀漫畫後，App 會自動記住章節與頁碼方便隨時續讀。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final entry = history[index];
                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _resumeEntry(context, entry),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 56,
                                  height: 78,
                                  child: MangaImageView(
                                    controller: controller,
                                    imageUrl: entry.coverUrl,
                                    referer: entry.chapterUrl,
                                    localPath: entry.localCoverPath,
                                    fit: BoxFit.cover,
                                    showRetryButton: false,
                                    compactPlaceholder: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.comicTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      entry.chapterTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(
                                      value: entry.progress,
                                      minHeight: 4,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Text(
                                          'P.${entry.pageIndex + 1} / ${entry.totalPages}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: cs.primary,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          dateFmt.format(entry.readAt),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (val) {
                                  if (val == 'detail') {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ComicDetailScreen(
                                          controller: controller,
                                          comicId: entry.comicId,
                                        ),
                                      ),
                                    );
                                  } else if (val == 'remove') {
                                    controller.removeHistoryEntry(entry.comicId);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'detail',
                                    child: Text('查看作品詳情'),
                                  ),
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text('刪除此紀錄'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
