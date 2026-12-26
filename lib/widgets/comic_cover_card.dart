import 'package:material_ui/material_ui.dart';
import '../models/comic.dart';
import '../state/app_controller.dart';
import 'manga_image_view.dart';

class ComicCoverCard extends StatelessWidget {
  final AppController controller;
  final Comic comic;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const ComicCoverCard({
    super.key,
    required this.controller,
    required this.comic,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final downloadedCount = comic.downloadedChapterCount;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MangaImageView(
                    controller: controller,
                    imageUrl: comic.coverUrl,
                    referer: comic.sourceUrl,
                    localPath: comic.localCoverPath,
                    fit: BoxFit.cover,
                    showRetryButton: false,
                    compactPlaceholder: true,
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        comic.isDemo
                            ? '示範'
                            : '${comic.chapters.length} 話',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (downloadedCount > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A34A).withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.offline_pin,
                              size: 11,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '$downloadedCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (comic.lastReadTotalPages > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: comic.readProgressRatio,
                        minHeight: 3.5,
                        backgroundColor: Colors.black.withValues(alpha: 0.45),
                        color: cs.primary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            comic.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            comic.lastReadTotalPages > 0
                ? '讀至 P.${comic.lastReadPage + 1}/${comic.lastReadTotalPages}'
                : comic.sourceHost,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
