import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/app_settings.dart';
import '../models/comic.dart';
import '../state/app_controller.dart';
import '../widgets/manga_image_view.dart';

class ReaderScreen extends StatefulWidget {
  final AppController controller;
  final String comicId;
  final ChapterItem initialChapter;
  final int initialPage;

  const ReaderScreen({
    super.key,
    required this.controller,
    required this.comicId,
    required this.initialChapter,
    this.initialPage = 0,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  late ChapterItem _chapter;
  late ReadingMode _readingMode;
  late ReaderBackground _bg;

  final ScrollController _webtoonScrollController = ScrollController();
  late PageController _pageController;
  final TransformationController _webtoonZoomController =
      TransformationController();

  int _currentPage = 0;
  bool _hudVisible = true;
  bool _loadingChapter = false;
  String? _loadError;
  bool _isSwitchingChapter = false;
  Timer? _progressDebounce;

  @override
  void initState() {
    super.initState();
    _chapter = widget.initialChapter;
    _readingMode = widget.controller.settings.defaultReadingMode;
    _bg = widget.controller.settings.readerBackground;
    _currentPage = widget.initialPage;
    _pageController = PageController(initialPage: widget.initialPage);
    _setSystemUi(visible: _hudVisible);
    _loadChapter(_chapter, targetPage: widget.initialPage);
  }

  @override
  void dispose() {
    _progressDebounce?.cancel();
    _saveProgressNow();
    _webtoonScrollController.dispose();
    _pageController.dispose();
    _webtoonZoomController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _setSystemUi({required bool visible}) {
    SystemChrome.setEnabledSystemUIMode(
      visible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
  }

  Comic? get _comic => widget.controller.findComicById(widget.comicId);

  Future<void> _loadChapter(
    ChapterItem chapter, {
    int targetPage = 0,
    bool forceRefetch = false,
  }) async {
    final comic = _comic;
    if (comic == null) return;

    setState(() {
      _loadingChapter = chapter.pages.isEmpty || forceRefetch;
      _loadError = null;
    });

    try {
      final loaded = await widget.controller.ensureChapterLoaded(
        comic: comic,
        chapter: chapter,
        forceRefetch: forceRefetch,
      );
      if (!mounted) return;
      final clampedPage = loaded.pages.isEmpty
          ? 0
          : targetPage.clamp(0, loaded.pages.length - 1);

      setState(() {
        _chapter = loaded;
        _currentPage = clampedPage;
        _loadingChapter = false;
      });

      _pageController.dispose();
      _pageController = PageController(initialPage: clampedPage);
      _webtoonZoomController.value = Matrix4.identity();

      _triggerPrefetch(clampedPage);
      _scheduleSaveProgress();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingChapter = false;
        _loadError = e.toString();
      });
    }
  }

  void _triggerPrefetch(int pageIndex) {
    widget.controller.imageCache.prefetchWindow(
      pages: _chapter.pages,
      currentIndex: pageIndex,
      settings: widget.controller.settings,
    );
  }

  void _scheduleSaveProgress() {
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(milliseconds: 450), _saveProgressNow);
  }

  void _saveProgressNow() {
    final comic = _comic;
    if (comic == null || _chapter.pages.isEmpty) return;
    unawaited(
      widget.controller.recordReadingProgress(
        comic: comic,
        chapter: _chapter,
        pageIndex: _currentPage,
        totalPages: _chapter.pages.length,
      ),
    );
  }

  void _onPageChanged(int index) {
    if (_chapter.pages.isEmpty) return;
    final safe = index.clamp(0, _chapter.pages.length - 1);
    if (safe == _currentPage) return;
    setState(() => _currentPage = safe);
    _triggerPrefetch(safe);
    _scheduleSaveProgress();
  }

  void _jumpToPage(int index) {
    if (_chapter.pages.isEmpty) return;
    final safe = index.clamp(0, _chapter.pages.length - 1);
    setState(() => _currentPage = safe);
    _triggerPrefetch(safe);
    _scheduleSaveProgress();

    if (_readingMode == ReadingMode.webtoon) {
      if (_webtoonScrollController.hasClients) {
        final max = _webtoonScrollController.position.maxScrollExtent;
        final ratio =
            _chapter.pages.length <= 1 ? 0.0 : safe / (_chapter.pages.length - 1);
        _webtoonScrollController.animateTo(
          max * ratio,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    } else if (_pageController.hasClients) {
      _pageController.jumpToPage(safe);
    }
  }

  void _toggleHud() {
    setState(() => _hudVisible = !_hudVisible);
    _setSystemUi(visible: _hudVisible);
  }

  void _switchReadingMode(ReadingMode nextMode) {
    if (nextMode == _readingMode) return;
    final savedPage = _currentPage;
    setState(() => _readingMode = nextMode);
    if (nextMode != ReadingMode.webtoon) {
      _pageController.dispose();
      _pageController = PageController(initialPage: savedPage);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpToPage(savedPage);
      });
    }
    unawaited(
      widget.controller.updateSettings(
        widget.controller.settings.copyWith(defaultReadingMode: nextMode),
      ),
    );
  }

  void _cycleBackground() {
    final values = ReaderBackground.values;
    final next = values[(values.indexOf(_bg) + 1) % values.length];
    setState(() => _bg = next);
    unawaited(
      widget.controller.updateSettings(
        widget.controller.settings.copyWith(readerBackground: next),
      ),
    );
  }

  Future<void> _goAdjacentChapter({required bool isNext}) async {
    final comic = _comic;
    if (comic == null || _isSwitchingChapter) return;

    setState(() => _isSwitchingChapter = true);
    try {
      final adjacent = await widget.controller.resolveAdjacentChapter(
        comic: comic,
        currentChapter: _chapter,
        isNext: isNext,
      );
      if (!mounted) return;
      if (adjacent == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isNext ? '已經是最後一話了' : '已經是第一話了'),
          ),
        );
        return;
      }
      await _loadChapter(adjacent, targetPage: 0);
      if (mounted && _webtoonScrollController.hasClients) {
        _webtoonScrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('切換章節失敗：$e')),
      );
    } finally {
      if (mounted) setState(() => _isSwitchingChapter = false);
    }
  }

  void _handlePageTap(TapUpDetails details, double width) {
    final x = details.globalPosition.dx;
    if (x < width * 0.28) {
      // Left zone
      if (_readingMode == ReadingMode.mangaRtl) {
        _goRelativePage(1);
      } else if (_readingMode == ReadingMode.mangaLtr) {
        _goRelativePage(-1);
      } else {
        _toggleHud();
      }
    } else if (x > width * 0.72) {
      // Right zone
      if (_readingMode == ReadingMode.mangaRtl) {
        _goRelativePage(-1);
      } else if (_readingMode == ReadingMode.mangaLtr) {
        _goRelativePage(1);
      } else {
        _toggleHud();
      }
    } else {
      _toggleHud();
    }
  }

  void _goRelativePage(int delta) {
    final target = _currentPage + delta;
    if (target >= 0 && target < _chapter.pages.length) {
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else if (target >= _chapter.pages.length) {
      _goAdjacentChapter(isNext: true);
    } else {
      _goAdjacentChapter(isNext: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final comic = _comic;
    final total = _chapter.pages.length;

    return Scaffold(
      backgroundColor: _bg.color,
      body: Stack(
        children: [
          Positioned.fill(child: _buildReaderBody(context)),
          if (_isSwitchingChapter)
            Positioned.fill(
              child: Container(
                color: Colors.black54,
                alignment: Alignment.center,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 12),
                    Text(
                      '正在載入章節並預抓圖片…',
                      style: TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          if (_hudVisible) _buildTopHud(context, comic),
          if (_hudVisible && total > 0) _buildBottomHud(context, total),
        ],
      ),
    );
  }

  Widget _buildReaderBody(BuildContext context) {
    if (_loadingChapter) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              '正在解析章節圖片…',
              style: TextStyle(color: _bg.textColor),
            ),
          ],
        ),
      );
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 44, color: _bg.textColor),
              const SizedBox(height: 12),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: _bg.textColor),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _loadChapter(_chapter, forceRefetch: true),
                icon: const Icon(Icons.refresh),
                label: const Text('重新抓取此話'),
              ),
            ],
          ),
        ),
      );
    }

    if (_chapter.pages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.image_not_supported_outlined,
                  size: 44, color: _bg.textColor),
              const SizedBox(height: 10),
              Text(
                '此頁面未擷取到符合條件的漫畫圖片',
                style: TextStyle(color: _bg.textColor),
              ),
              const SizedBox(height: 8),
              Text(
                '可前往「設定」調低最小尺寸過濾或啟用代理轉發後再重試。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: _bg.textColor.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_readingMode == ReadingMode.webtoon) {
      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.maxScrollExtent > 0 &&
              _chapter.pages.length > 1) {
            final ratio = (notification.metrics.pixels /
                    notification.metrics.maxScrollExtent)
                .clamp(0.0, 1.0);
            final estPage =
                (ratio * (_chapter.pages.length - 1)).round();
            _onPageChanged(estPage);
          }
          return false;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _toggleHud,
          child: InteractiveViewer(
            transformationController: _webtoonZoomController,
            minScale: 1.0,
            maxScale: 3.5,
            child: ListView.builder(
              controller: _webtoonScrollController,
              scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
              padding: EdgeInsets.zero,
              itemCount: _chapter.pages.length + 1,
              itemBuilder: (context, index) {
                if (index == _chapter.pages.length) {
                  return _buildEndOfChapterCard(context);
                }
                final page = _chapter.pages[index];
                return MangaImageView(
                  controller: widget.controller,
                  imageUrl: page.imageUrl,
                  referer: page.referer,
                  localPath: page.localPath,
                  fit: BoxFit.fitWidth,
                  width: MediaQuery.sizeOf(context).width,
                );
              },
            ),
          ),
        ),
      );
    }

    // Manga horizontal page mode (RTL / LTR)
    final width = MediaQuery.sizeOf(context).width;
    return PageView.builder(
      controller: _pageController,
      reverse: _readingMode == ReadingMode.mangaRtl,
      itemCount: _chapter.pages.length,
      onPageChanged: _onPageChanged,
      itemBuilder: (context, index) {
        final page = _chapter.pages[index];
        return GestureDetector(
          onTapUp: (details) => _handlePageTap(details, width),
          child: InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: Center(
              child: MangaImageView(
                controller: widget.controller,
                imageUrl: page.imageUrl,
                referer: page.referer,
                localPath: page.localPath,
                fit: BoxFit.contain,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEndOfChapterCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 72),
      color: _bg.color,
      child: Column(
        children: [
          Text(
            '本章閱讀完畢（${_chapter.title}）',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _bg.textColor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _goAdjacentChapter(isNext: false),
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('上一話'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _goAdjacentChapter(isNext: true),
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('下一話'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopHud(BuildContext context, Comic? comic) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.85),
              Colors.black.withValues(alpha: 0.0),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      comic?.title ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                      ),
                    ),
                    Text(
                      _chapter.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (comic != null && !comic.isDemo)
                IconButton(
                  tooltip: '重新抓取本章',
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: () =>
                      _loadChapter(_chapter, targetPage: _currentPage, forceRefetch: true),
                ),
              IconButton(
                tooltip: '切換背景色（目前：${_bg.label}）',
                icon: const Icon(Icons.brightness_6_outlined, color: Colors.white),
                onPressed: _cycleBackground,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomHud(BuildContext context, int total) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withValues(alpha: 0.9),
              Colors.black.withValues(alpha: 0.72),
              Colors.transparent,
            ],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'P.${_currentPage + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: _currentPage.toDouble().clamp(
                            0.0,
                            (total - 1).toDouble().clamp(0.0, double.infinity),
                          ),
                      min: 0,
                      max: (total - 1).toDouble().clamp(1.0, double.infinity),
                      onChanged: total <= 1
                          ? null
                          : (val) => _jumpToPage(val.round()),
                    ),
                  ),
                  Text(
                    '$total',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: '上一話',
                    onPressed: () => _goAdjacentChapter(isNext: false),
                    icon: const Icon(Icons.skip_previous, color: Colors.white),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: ReadingMode.values.map((m) {
                          final selected = _readingMode == m;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                m.label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: selected ? Colors.black : Colors.white,
                                ),
                              ),
                              selected: selected,
                              selectedColor: Colors.white,
                              backgroundColor: Colors.white12,
                              side: BorderSide.none,
                              onSelected: (_) => _switchReadingMode(m),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '下一話',
                    onPressed: () => _goAdjacentChapter(isNext: true),
                    icon: const Icon(Icons.skip_next, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
