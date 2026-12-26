import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/comic.dart';

class DemoComicService {
  static const String demoComicId = 'demo_starport_courier';

  Future<Comic> ensureDemoComic() async {
    final docDir = await getApplicationDocumentsDirectory();
    final demoDir = Directory(p.join(docDir.path, 'demo_comic_v1'));
    if (!await demoDir.exists()) {
      await demoDir.create(recursive: true);
    }

    final coverPath = p.join(demoDir.path, 'cover.png');
    if (!await File(coverPath).exists()) {
      await _renderCover(coverPath);
    }

    final ch1Pages = await _ensureChapterPages(
      dir: demoDir,
      chapterId: 'demo_ch_1',
      referer: 'demo://starport/chapter/1',
      specs: const [
        _DemoPageSpec(
          chapterLabel: '第 1 話 · 霧夜來信',
          pageNumber: 1,
          topColor: Color(0xFF0E1729),
          bottomColor: Color(0xFF283E5E),
          accentColor: Color(0xFFFF7A59),
          caption: '2147 年，浮空港區第九燈塔',
          dialogue: '「今晚的貨櫃船\n比表定晚了十四分鐘。」',
          sceneStyle: _SceneStyle.skyline,
        ),
        _DemoPageSpec(
          chapterLabel: '第 1 話 · 霧夜來信',
          pageNumber: 2,
          topColor: Color(0xFF1A2233),
          bottomColor: Color(0xFF3E4C63),
          accentColor: Color(0xFFFBBF24),
          caption: '沒有署名、只蓋了星軌火漆的信封',
          dialogue: '「送去舊鐘樓，\n天亮前務必交給本人。」',
          sceneStyle: _SceneStyle.envelope,
        ),
        _DemoPageSpec(
          chapterLabel: '第 1 話 · 霧夜來信',
          pageNumber: 3,
          topColor: Color(0xFF23192D),
          bottomColor: Color(0xFF4F2B47),
          accentColor: Color(0xFFFB7185),
          caption: '高架軌道 · 疾行',
          dialogue: '「喂！前面的信差，\n這裡晚上禁止滑行！」',
          sceneStyle: _SceneStyle.speedLines,
        ),
        _DemoPageSpec(
          chapterLabel: '第 1 話 · 霧夜來信',
          pageNumber: 4,
          topColor: Color(0xFF111D29),
          bottomColor: Color(0xFF1E3A4C),
          accentColor: Color(0xFF38BDF8),
          caption: '雨停後的反光屋瓦',
          dialogue: '「……鐘樓的燈，\n原來還亮著。」',
          sceneStyle: _SceneStyle.tower,
        ),
      ],
    );

    final ch2Pages = await _ensureChapterPages(
      dir: demoDir,
      chapterId: 'demo_ch_2',
      referer: 'demo://starport/chapter/2',
      specs: const [
        _DemoPageSpec(
          chapterLabel: '第 2 話 · 晨光航道',
          pageNumber: 1,
          topColor: Color(0xFF1F2B46),
          bottomColor: Color(0xFFD97757),
          accentColor: Color(0xFFFDE68A),
          caption: '黎明前的鐘面微響',
          dialogue: '「這是三年前停飛的那班\n氣象艇發出的訊號……」',
          sceneStyle: _SceneStyle.horizon,
        ),
        _DemoPageSpec(
          chapterLabel: '第 2 話 · 晨光航道',
          pageNumber: 2,
          topColor: Color(0xFF2B223B),
          bottomColor: Color(0xFF9C4D60),
          accentColor: Color(0xFFFCA5A5),
          caption: '第一道越過雲層的航線燈',
          dialogue: '「他們從來沒忘記\n回來的路。」',
          sceneStyle: _SceneStyle.skyline,
        ),
        _DemoPageSpec(
          chapterLabel: '第 2 話 · 晨光航道',
          pageNumber: 3,
          topColor: Color(0xFF14242E),
          bottomColor: Color(0xFF2A5A63),
          accentColor: Color(0xFF6EE7B7),
          caption: '下一站：雲海郵政總署',
          dialogue: '「把回信準備好，\n下一班船要出發了！」',
          sceneStyle: _SceneStyle.speedLines,
        ),
        _DemoPageSpec(
          chapterLabel: '第 2 話 · 晨光航道',
          pageNumber: 4,
          topColor: Color(0xFF0E131F),
          bottomColor: Color(0xFF2D3748),
          accentColor: Color(0xFFFF6B61),
          caption: '（內建示範篇完 — 貼上網址即可抓取更多漫畫）',
          dialogue: '「切換條漫 / 日漫翻頁，\n或打包匯出 CBZ 試試看！」',
          sceneStyle: _SceneStyle.tower,
        ),
      ],
    );

    final ch1Bytes = await _sumLocalBytes(ch1Pages);
    final ch2Bytes = await _sumLocalBytes(ch2Pages);

    return Comic(
      id: demoComicId,
      title: '星港信差',
      sourceUrl: 'demo://starport',
      coverUrl: 'demo://starport/cover.png',
      localCoverPath: coverPath,
      author: '漫流示範工作室',
      description:
          '內建離線示範漫畫，供您立即體驗「條漫直向捲動」、「日漫右→左／左→右翻頁」、縮放手勢、上下話連續閱讀與 CBZ 打包匯出功能。',
      isBookmarked: true,
      isDemo: true,
      addedAt: DateTime.now(),
      chapters: [
        ChapterItem(
          id: 'demo_ch_1',
          title: '第 1 話 · 霧夜來信',
          url: 'demo://starport/chapter/1',
          order: 0,
          pages: ch1Pages,
          nextChapterUrl: 'demo://starport/chapter/2',
          catalogUrl: 'demo://starport',
          isDownloaded: true,
          downloadedBytes: ch1Bytes,
          fetchedAt: DateTime.now(),
        ),
        ChapterItem(
          id: 'demo_ch_2',
          title: '第 2 話 · 晨光航道',
          url: 'demo://starport/chapter/2',
          order: 1,
          pages: ch2Pages,
          prevChapterUrl: 'demo://starport/chapter/1',
          catalogUrl: 'demo://starport',
          isDownloaded: true,
          downloadedBytes: ch2Bytes,
          fetchedAt: DateTime.now(),
        ),
      ],
    );
  }

  Future<int> _sumLocalBytes(List<ComicPage> pages) async {
    var total = 0;
    for (final page in pages) {
      if (page.localPath != null) {
        final f = File(page.localPath!);
        if (await f.exists()) total += await f.length();
      }
    }
    return total;
  }

  Future<List<ComicPage>> _ensureChapterPages({
    required Directory dir,
    required String chapterId,
    required String referer,
    required List<_DemoPageSpec> specs,
  }) async {
    final pages = <ComicPage>[];
    for (var i = 0; i < specs.length; i++) {
      final path = p.join(dir.path, '${chapterId}_${i + 1}.png');
      if (!await File(path).exists()) {
        await _renderPage(path, specs[i]);
      }
      pages.add(
        ComicPage(
          index: i,
          imageUrl: 'demo://starport/$chapterId/${i + 1}.png',
          referer: referer,
          localPath: path,
          widthHint: 720,
          heightHint: 1080,
          sourceTag: 'demo',
        ),
      );
    }
    return pages;
  }

  Future<void> _renderCover(String outPath) async {
    const w = 600.0;
    const h = 840.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF0E1729), Color(0xFF1F304D), Color(0xFFBA5244)],
      ).createShader(const Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), bgPaint);

    // Stars
    final rng = math.Random(42);
    final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.72);
    for (var i = 0; i < 65; i++) {
      final x = rng.nextDouble() * w;
      final y = rng.nextDouble() * (h * 0.52);
      final r = 0.8 + rng.nextDouble() * 2.1;
      canvas.drawCircle(Offset(x, y), r, starPaint);
    }

    // Moon / Beacon
    canvas.drawCircle(
      const Offset(450, 175),
      72,
      Paint()..color = const Color(0xFFFFE4B5).withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      const Offset(450, 175),
      46,
      Paint()..color = const Color(0xFFFFF1CC),
    );

    // Skyline silhouette
    final skyPath = Path()
      ..moveTo(0, h)
      ..lineTo(0, 560)
      ..lineTo(75, 560)
      ..lineTo(75, 480)
      ..lineTo(145, 480)
      ..lineTo(145, 540)
      ..lineTo(220, 540)
      ..lineTo(220, 390)
      ..lineTo(260, 355)
      ..lineTo(300, 390)
      ..lineTo(300, 515)
      ..lineTo(395, 515)
      ..lineTo(395, 465)
      ..lineTo(480, 465)
      ..lineTo(480, 545)
      ..lineTo(w, 545)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(skyPath, Paint()..color = const Color(0xFF0A0F18));

    // Tower beacon beam
    final beamPath = Path()
      ..moveTo(260, 385)
      ..lineTo(0, 290)
      ..lineTo(0, 360)
      ..close();
    canvas.drawPath(
      beamPath,
      Paint()..color = const Color(0xFFFFE599).withValues(alpha: 0.16),
    );
    canvas.drawCircle(
      const Offset(260, 385),
      9,
      Paint()..color = const Color(0xFFFFD166),
    );

    // Editorial frame
    canvas.drawRect(
      const Rect.fromLTWH(24, 24, w - 48, h - 48),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    _drawParagraph(
      canvas,
      text: 'DEMO EDITION',
      rect: const Rect.fromLTWH(44, 52, 260, 30),
      fontSize: 16,
      color: const Color(0xFFFFC1B6),
      weight: FontWeight.w700,
    );
    _drawParagraph(
      canvas,
      text: '星港信差',
      rect: const Rect.fromLTWH(44, 620, w - 88, 92),
      fontSize: 70,
      color: Colors.white,
      weight: FontWeight.w900,
    );
    _drawParagraph(
      canvas,
      text: 'STARPORT COURIER  ·  漫流示範工作室',
      rect: const Rect.fromLTWH(46, 718, w - 92, 42),
      fontSize: 18,
      color: Colors.white70,
      weight: FontWeight.w500,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data != null) {
      await File(outPath).writeAsBytes(data.buffer.asUint8List(), flush: true);
    }
  }

  Future<void> _renderPage(String outPath, _DemoPageSpec spec) async {
    const w = 720.0;
    const h = 1080.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

    // Paper background
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFF9F7F2),
    );

    // Header metadata strip
    _drawParagraph(
      canvas,
      text: spec.chapterLabel,
      rect: const Rect.fromLTWH(38, 22, 460, 34),
      fontSize: 18,
      color: const Color(0xFF4B5563),
      weight: FontWeight.w600,
    );
    _drawParagraph(
      canvas,
      text: 'P.${spec.pageNumber}',
      rect: const Rect.fromLTWH(590, 22, 92, 34),
      fontSize: 18,
      color: const Color(0xFF4B5563),
      weight: FontWeight.w700,
      align: TextAlign.right,
    );

    // Top main panel
    const topPanel = Rect.fromLTWH(34, 66, w - 68, 560);
    _drawScenePanel(canvas, topPanel, spec);

    // Bottom split panels
    const leftPanel = Rect.fromLTWH(34, 646, 316, 360);
    const rightPanel = Rect.fromLTWH(370, 646, 316, 360);

    _drawTonePanel(canvas, leftPanel, spec.accentColor, spec.caption);
    _drawDialoguePanel(canvas, rightPanel, spec.topColor, spec.dialogue);

    // Footer bar
    _drawParagraph(
      canvas,
      text: 'MangaFlow 漫流 · 離線示範頁',
      rect: const Rect.fromLTWH(34, 1024, w - 68, 30),
      fontSize: 14,
      color: const Color(0xFF9CA3AF),
      align: TextAlign.center,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data != null) {
      await File(outPath).writeAsBytes(data.buffer.asUint8List(), flush: true);
    }
  }

  void _drawScenePanel(Canvas canvas, Rect rect, _DemoPageSpec spec) {
    canvas.save();
    canvas.clipRect(rect);

    final bg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [spec.topColor, spec.bottomColor],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    // Halftone dot texture
    final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.08);
    for (var y = rect.top + 18; y < rect.bottom; y += 28) {
      for (var x = rect.left + 18; x < rect.right; x += 28) {
        canvas.drawCircle(Offset(x, y), 2.1, dotPaint);
      }
    }

    switch (spec.sceneStyle) {
      case _SceneStyle.skyline:
        canvas.drawCircle(
          Offset(rect.left + 150, rect.top + 145),
          60,
          Paint()..color = spec.accentColor.withValues(alpha: 0.85),
        );
        final path = Path()
          ..moveTo(rect.left, rect.bottom)
          ..lineTo(rect.left, rect.bottom - 140)
          ..lineTo(rect.left + 120, rect.bottom - 140)
          ..lineTo(rect.left + 120, rect.bottom - 240)
          ..lineTo(rect.left + 230, rect.bottom - 240)
          ..lineTo(rect.left + 230, rect.bottom - 165)
          ..lineTo(rect.left + 350, rect.bottom - 165)
          ..lineTo(rect.left + 350, rect.bottom - 310)
          ..lineTo(rect.left + 420, rect.bottom - 310)
          ..lineTo(rect.left + 420, rect.bottom - 180)
          ..lineTo(rect.right, rect.bottom - 180)
          ..lineTo(rect.right, rect.bottom)
          ..close();
        canvas.drawPath(path, Paint()..color = const Color(0xFF0A0D12));
      case _SceneStyle.envelope:
        final env = Rect.fromCenter(
          center: rect.center,
          width: 390,
          height: 240,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(env, const Radius.circular(10)),
          Paint()..color = const Color(0xFFF6EFE2),
        );
        final flap = Path()
          ..moveTo(env.left, env.top)
          ..lineTo(env.center.dx, env.center.dy + 20)
          ..lineTo(env.right, env.top)
          ..close();
        canvas.drawPath(flap, Paint()..color = const Color(0xFFE7DCCA));
        canvas.drawCircle(
          Offset(env.center.dx, env.center.dy + 22),
          28,
          Paint()..color = const Color(0xFFDC2626),
        );
      case _SceneStyle.speedLines:
        final linePaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.45)
          ..strokeWidth = 3;
        final center = Offset(rect.center.dx + 40, rect.center.dy);
        for (var i = 0; i < 36; i++) {
          final angle = (i * math.pi * 2) / 36;
          final p1 = center + Offset(math.cos(angle) * 120, math.sin(angle) * 120);
          final p2 = center + Offset(math.cos(angle) * 520, math.sin(angle) * 520);
          canvas.drawLine(p1, p2, linePaint);
        }
        canvas.drawCircle(
          center,
          68,
          Paint()..color = spec.accentColor,
        );
      case _SceneStyle.tower:
        final tower = Rect.fromLTWH(rect.center.dx - 55, rect.top + 110, 110, 460);
        canvas.drawRect(tower, Paint()..color = const Color(0xFF0B111A));
        canvas.drawCircle(
          Offset(rect.center.dx, rect.top + 195),
          38,
          Paint()..color = spec.accentColor,
        );
        canvas.drawCircle(
          Offset(rect.center.dx, rect.top + 195),
          26,
          Paint()..color = Colors.white,
        );
      case _SceneStyle.horizon:
        canvas.drawCircle(
          Offset(rect.center.dx, rect.bottom - 140),
          140,
          Paint()..color = spec.accentColor.withValues(alpha: 0.9),
        );
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.bottom - 140, rect.width, 140),
          Paint()..color = const Color(0xFF141A26),
        );
    }

    canvas.restore();
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF111827)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  void _drawTonePanel(Canvas canvas, Rect rect, Color accent, String caption) {
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(rect, Paint()..color = const Color(0xFFFFFFFF));

    final stripePaint = Paint()
      ..color = accent.withValues(alpha: 0.16)
      ..strokeWidth = 10;
    for (var i = -rect.height; i < rect.width + rect.height; i += 28) {
      canvas.drawLine(
        Offset(rect.left + i, rect.top),
        Offset(rect.left + i - 140, rect.bottom),
        stripePaint,
      );
    }

    final box = Rect.fromLTWH(rect.left + 26, rect.top + 48, rect.width - 52, 220);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(8)),
      Paint()..color = const Color(0xFF111827),
    );
    _drawParagraph(
      canvas,
      text: caption,
      rect: box.deflate(22),
      fontSize: 28,
      color: Colors.white,
      weight: FontWeight.w700,
      align: TextAlign.center,
    );
    canvas.restore();

    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF111827)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  void _drawDialoguePanel(
    Canvas canvas,
    Rect rect,
    Color baseColor,
    String dialogue,
  ) {
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()..color = baseColor.withValues(alpha: 0.92),
    );

    final bubble = Rect.fromLTWH(rect.left + 22, rect.top + 44, rect.width - 44, 240);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bubble, const Radius.circular(42)),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bubble, const Radius.circular(42)),
      Paint()
        ..color = const Color(0xFF111827)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    _drawParagraph(
      canvas,
      text: dialogue,
      rect: bubble.deflate(24),
      fontSize: 26,
      color: const Color(0xFF111827),
      weight: FontWeight.w700,
      align: TextAlign.center,
    );
    canvas.restore();

    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF111827)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  void _drawParagraph(
    Canvas canvas, {
    required String text,
    required Rect rect,
    required double fontSize,
    required Color color,
    FontWeight weight = FontWeight.w500,
    TextAlign align = TextAlign.left,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: align,
        fontSize: fontSize,
        fontWeight: weight,
        height: 1.35,
      ),
    )
      ..pushStyle(ui.TextStyle(color: color, fontSize: fontSize, fontWeight: weight))
      ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: rect.width));
    final dy = rect.top + (rect.height - paragraph.height) / 2;
    canvas.drawParagraph(paragraph, Offset(rect.left, math.max(rect.top, dy)));
  }
}

enum _SceneStyle { skyline, envelope, speedLines, tower, horizon }

class _DemoPageSpec {
  final String chapterLabel;
  final int pageNumber;
  final Color topColor;
  final Color bottomColor;
  final Color accentColor;
  final String caption;
  final String dialogue;
  final _SceneStyle sceneStyle;

  const _DemoPageSpec({
    required this.chapterLabel,
    required this.pageNumber,
    required this.topColor,
    required this.bottomColor,
    required this.accentColor,
    required this.caption,
    required this.dialogue,
    required this.sceneStyle,
  });
}
