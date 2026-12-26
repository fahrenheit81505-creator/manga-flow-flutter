import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/comic.dart';
import '../services/id_util.dart';
import '../state/app_controller.dart';
import '../widgets/manga_image_view.dart';
import 'comic_detail_screen.dart';
import 'reader_screen.dart';

class ImportScreen extends StatefulWidget {
  final AppController controller;
  final VoidCallback onAddedToShelf;

  const ImportScreen({
    super.key,
    required this.controller,
    required this.onAddedToShelf,
  });

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final TextEditingController _urlController = TextEditingController();
  ParseMode _mode = ParseMode.auto;
  bool _parsing = false;
  String? _error;
  ParseResult? _result;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('剪貼簿目前沒有文字內容')),
      );
      return;
    }
    _urlController.text = text;
    setState(() => _error = null);
  }

  Future<void> _parse() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '請先貼上漫畫頁面或目錄網址');
      return;
    }
    if (IdUtil.normalizeHttpUrl(raw) == null) {
      setState(() => _error = '網址格式無效，請輸入正確的 http:// 或 https:// 網址');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _parsing = true;
      _error = null;
      _result = null;
    });

    try {
      final res = await widget.controller.parseUrl(raw, mode: _mode);
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _result = res;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _addAndOpenDetail(ParseResult res) async {
    final comic = widget.controller.buildComicFromParseResult(res);
    final saved = await widget.controller.saveComicToBookshelf(comic);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已加入書架：${saved.title}')),
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ComicDetailScreen(
          controller: widget.controller,
          comicId: saved.id,
        ),
      ),
    );
  }

  Future<void> _readImmediately(ParseResult res) async {
    final comic = widget.controller.buildComicFromParseResult(res);
    final saved = await widget.controller.saveComicToBookshelf(comic);
    if (!mounted) return;

    if (res.pages.isNotEmpty) {
      final chapter = ChapterItem(
        id: IdUtil.hashId(res.url),
        title: res.title.isEmpty ? '本頁內容' : res.title,
        url: res.url,
        order: 0,
        pages: res.pages,
        prevChapterUrl: res.prevChapterUrl,
        nextChapterUrl: res.nextChapterUrl,
        catalogUrl: res.catalogUrl,
        fetchedAt: DateTime.now(),
      );
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            controller: widget.controller,
            comicId: saved.id,
            initialChapter: chapter,
          ),
        ),
      );
    } else if (saved.chapters.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            controller: widget.controller,
            comicId: saved.id,
            initialChapter: saved.chapters.first,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final recent = widget.controller.recentUrls;
        return Scaffold(
          appBar: AppBar(title: const Text('貼上網址抓內容')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '輸入作品目錄頁、單話閱讀頁或圖片直連網址',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '自動支援 data-src / data-original 懶載入、srcset 高畫質選圖、Script 內嵌網址、防盜鏈 Referer，並自動過濾小圖與廣告。',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _parse(),
                        decoration: InputDecoration(
                          hintText: 'https://example.com/manga/chapter-1',
                          prefixIcon: const Icon(Icons.link),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_urlController.text.isNotEmpty)
                                IconButton(
                                  tooltip: '清空',
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _urlController.clear();
                                    setState(() => _error = null);
                                  },
                                ),
                              IconButton(
                                tooltip: '從剪貼簿貼上',
                                icon: const Icon(Icons.content_paste, size: 20),
                                onPressed: _pasteFromClipboard,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: ParseMode.values.map((m) {
                          return ChoiceChip(
                            label: Text(m.label),
                            selected: _mode == m,
                            onSelected: (_) => setState(() => _mode = m),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _parsing ? null : _parse,
                          icon: _parsing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.travel_explore),
                          label: Text(_parsing ? '正在解析網頁…' : '自動抓取內容'),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.errorContainer.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.error_outline,
                                  size: 18, color: cs.error),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_result != null) ...[
                const SizedBox(height: 16),
                _ParseResultCard(
                  controller: widget.controller,
                  result: _result!,
                  onAddToShelf: () => _addAndOpenDetail(_result!),
                  onReadNow: () => _readImmediately(_result!),
                ),
              ],
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  '最近解析過的網址',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                ...recent.map(
                  (url) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.history, size: 18),
                      title: Text(
                        url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                      trailing: const Icon(Icons.north_west, size: 16),
                      onTap: () {
                        _urlController.text = url;
                        _parse();
                      },
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Card(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.shield_outlined, size: 18),
                          SizedBox(width: 6),
                          Text(
                            '防盜鏈與代理說明',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'App 原生抓圖預設會自動帶入來源頁 Referer 與瀏覽器 User-Agent，可直接讀取多數有防盜鏈檢查的圖片。如遇網站封鎖 IP 或回傳 403，可至「設定」啟用自訂代理伺服器轉發範本。本 App 不支援繞過驗證碼、登入牆或付費限制。',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ParseResultCard extends StatelessWidget {
  final AppController controller;
  final ParseResult result;
  final VoidCallback onAddToShelf;
  final VoidCallback onReadNow;

  const _ParseResultCard({
    required this.controller,
    required this.result,
    required this.onAddToShelf,
    required this.onReadNow,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (result.coverUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 78,
                      height: 108,
                      child: MangaImageView(
                        controller: controller,
                        imageUrl: result.coverUrl,
                        referer: result.url,
                        fit: BoxFit.cover,
                        showRetryButton: false,
                        compactPlaceholder: true,
                      ),
                    ),
                  ),
                if (result.coverUrl.isNotEmpty) const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          result.pageType.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        result.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (result.author.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          '作者：${result.author}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        '圖片 ${result.pages.length} 張 · 章節 ${result.chapters.length} 話',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (result.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                result.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: cs.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: result.diagnostics
                  .map(
                    (d) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(d, style: const TextStyle(fontSize: 11.5)),
                    ),
                  )
                  .toList(),
            ),
            if (result.pages.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                '圖片預覽',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 108,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: result.pages.take(8).length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final page = result.pages[idx];
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 78,
                        child: MangaImageView(
                          controller: controller,
                          imageUrl: page.imageUrl,
                          referer: page.referer,
                          fit: BoxFit.cover,
                          compactPlaceholder: true,
                          showRetryButton: false,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            if (result.chapters.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '偵測到的章節（前 ${result.chapters.take(6).length} 話）',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: result.chapters
                    .take(6)
                    .map(
                      (ch) => Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          ch.title,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onAddToShelf,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('加入書架'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (result.pages.isEmpty && result.chapters.isEmpty)
                        ? null
                        : onReadNow,
                    icon: const Icon(Icons.menu_book),
                    label: const Text('立即閱讀'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
