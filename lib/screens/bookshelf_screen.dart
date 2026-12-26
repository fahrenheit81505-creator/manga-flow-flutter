import 'package:material_ui/material_ui.dart';
import '../models/comic.dart';
import '../state/app_controller.dart';
import '../widgets/comic_cover_card.dart';
import '../widgets/manga_image_view.dart';
import 'comic_detail_screen.dart';
import 'reader_screen.dart';

class BookshelfScreen extends StatefulWidget {
  final AppController controller;
  final VoidCallback onGoToImport;

  const BookshelfScreen({
    super.key,
    required this.controller,
    required this.onGoToImport,
  });

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _onlyDownloaded = false;
  bool _gridView = true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openComicDetail(Comic comic) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ComicDetailScreen(
          controller: widget.controller,
          comicId: comic.id,
        ),
      ),
    );
  }

  void _continueReading(Comic comic) {
    final targetChapter = comic.findChapterById(comic.lastReadChapterId) ??
        (comic.chapters.isNotEmpty ? comic.chapters.first : null);
    if (targetChapter == null) {
      _openComicDetail(comic);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          controller: widget.controller,
          comicId: comic.id,
          initialChapter: targetChapter,
          initialPage: comic.lastReadChapterId == targetChapter.id
              ? comic.lastReadPage
              : 0,
        ),
      ),
    );
  }

  Future<void> _confirmRemove(Comic comic) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移出書架'),
        content: Text('確定要移除「${comic.title}」及其本機離線檔案嗎？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.removeComic(comic.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final allComics = widget.controller.comics;
        final filtered = allComics.where((comic) {
          if (_onlyDownloaded && comic.downloadedChapterCount == 0) {
            return false;
          }
          if (_query.trim().isNotEmpty) {
            final q = _query.trim().toLowerCase();
            return comic.title.toLowerCase().contains(q) ||
                comic.author.toLowerCase().contains(q) ||
                comic.sourceHost.toLowerCase().contains(q);
          }
          return true;
        }).toList();

        Comic? latestRead;
        for (final c in allComics) {
          if (c.lastReadAt != null &&
              (latestRead == null ||
                  c.lastReadAt!.isAfter(latestRead.lastReadAt!))) {
            latestRead = c;
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('漫流書架'),
            actions: [
              IconButton(
                tooltip: _gridView ? '切換為列表' : '切換為網格',
                icon: Icon(
                  _gridView ? Icons.view_list_outlined : Icons.grid_view,
                ),
                onPressed: () => setState(() => _gridView = !_gridView),
              ),
              IconButton(
                tooltip: '匯入網址',
                icon: const Icon(Icons.add_link),
                onPressed: widget.onGoToImport,
              ),
            ],
          ),
          body: !widget.controller.initialized
              ? const Center(child: CircularProgressIndicator())
              : CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (latestRead != null) ...[
                              _ContinueReadingBanner(
                                controller: widget.controller,
                                comic: latestRead,
                                onTap: () => _continueReading(latestRead!),
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextField(
                              controller: _searchController,
                              onChanged: (v) => setState(() => _query = v),
                              decoration: InputDecoration(
                                hintText: '搜尋書名、作者或網站…',
                                prefixIcon: const Icon(Icons.search, size: 20),
                                suffixIcon: _query.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close, size: 18),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _query = '');
                                        },
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                FilterChip(
                                  label: Text('全部 (${allComics.length})'),
                                  selected: !_onlyDownloaded,
                                  onSelected: (_) =>
                                      setState(() => _onlyDownloaded = false),
                                ),
                                const SizedBox(width: 8),
                                FilterChip(
                                  label: Text(
                                    '已離線 (${allComics.where((c) => c.downloadedChapterCount > 0).length})',
                                  ),
                                  selected: _onlyDownloaded,
                                  onSelected: (_) =>
                                      setState(() => _onlyDownloaded = true),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (filtered.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.menu_book_outlined,
                                  size: 52,
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  allComics.isEmpty
                                      ? '書架目前是空的'
                                      : '沒有符合篩選條件的作品',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  allComics.isEmpty
                                      ? '貼上任何漫畫或圖集網址，App 會自動抓取圖片與章節列表。'
                                      : '試著清除搜尋關鍵字或切換篩選條件。',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                if (allComics.isEmpty)
                                  FilledButton.icon(
                                    onPressed: widget.onGoToImport,
                                    icon: const Icon(Icons.add_link),
                                    label: const Text('貼上網址開始抓圖'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (_gridView)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        sliver: SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 155,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 12,
                            childAspectRatio: 0.59,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final comic = filtered[index];
                              return ComicCoverCard(
                                controller: widget.controller,
                                comic: comic,
                                onTap: () => _openComicDetail(comic),
                                onLongPress: () => _confirmRemove(comic),
                              );
                            },
                            childCount: filtered.length,
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        sliver: SliverList.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final comic = filtered[index];
                            return Card(
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 48,
                                    height: 66,
                                    child: MangaImageView(
                                      controller: widget.controller,
                                      imageUrl: comic.coverUrl,
                                      referer: comic.sourceUrl,
                                      localPath: comic.localCoverPath,
                                      fit: BoxFit.cover,
                                      showRetryButton: false,
                                      compactPlaceholder: true,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  comic.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${comic.chapters.length} 話 · 已離線 ${comic.downloadedChapterCount} 話 · ${comic.sourceHost}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _confirmRemove(comic),
                                ),
                                onTap: () => _openComicDetail(comic),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: widget.onGoToImport,
            icon: const Icon(Icons.add_link),
            label: const Text('匯入網址'),
          ),
        );
      },
    );
  }
}

class _ContinueReadingBanner extends StatelessWidget {
  final AppController controller;
  final Comic comic;
  final VoidCallback onTap;

  const _ContinueReadingBanner({
    required this.controller,
    required this.comic,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final chapter = comic.findChapterById(comic.lastReadChapterId);

    return Card(
      color: cs.primaryContainer.withValues(alpha: 0.42),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 48,
                  height: 64,
                  child: MangaImageView(
                    controller: controller,
                    imageUrl: comic.coverUrl,
                    referer: comic.sourceUrl,
                    localPath: comic.localCoverPath,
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
                      '繼續閱讀',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      comic.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${chapter?.title ?? '上次章節'} · P.${comic.lastReadPage + 1}/${comic.lastReadTotalPages}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                child: const Text('續讀'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
