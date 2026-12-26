enum ParseMode {
  auto('自動辨識'),
  imagesOnly('強制抓圖'),
  chaptersOnly('強制目錄');

  final String label;
  const ParseMode(this.label);
}

enum ParsedPageType {
  catalog('作品目錄'),
  chapter('單話閱讀'),
  mixed('目錄＋圖片'),
  directImage('單張圖片');

  final String label;
  const ParsedPageType(this.label);
}

class ComicPage {
  final int index;
  final String imageUrl;
  final String referer;
  final String? localPath;
  final int? widthHint;
  final int? heightHint;
  final String sourceTag;

  const ComicPage({
    required this.index,
    required this.imageUrl,
    required this.referer,
    this.localPath,
    this.widthHint,
    this.heightHint,
    this.sourceTag = 'img',
  });

  ComicPage copyWith({
    int? index,
    String? imageUrl,
    String? referer,
    String? localPath,
    int? widthHint,
    int? heightHint,
    String? sourceTag,
  }) {
    return ComicPage(
      index: index ?? this.index,
      imageUrl: imageUrl ?? this.imageUrl,
      referer: referer ?? this.referer,
      localPath: localPath ?? this.localPath,
      widthHint: widthHint ?? this.widthHint,
      heightHint: heightHint ?? this.heightHint,
      sourceTag: sourceTag ?? this.sourceTag,
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'imageUrl': imageUrl,
        'referer': referer,
        'localPath': localPath,
        'widthHint': widthHint,
        'heightHint': heightHint,
        'sourceTag': sourceTag,
      };

  factory ComicPage.fromJson(Map<String, dynamic> json) {
    return ComicPage(
      index: (json['index'] as num?)?.toInt() ?? 0,
      imageUrl: json['imageUrl'] as String? ?? '',
      referer: json['referer'] as String? ?? '',
      localPath: json['localPath'] as String?,
      widthHint: (json['widthHint'] as num?)?.toInt(),
      heightHint: (json['heightHint'] as num?)?.toInt(),
      sourceTag: json['sourceTag'] as String? ?? 'img',
    );
  }
}

class ChapterItem {
  final String id;
  final String title;
  final String url;
  final int order;
  final List<ComicPage> pages;
  final String? prevChapterUrl;
  final String? nextChapterUrl;
  final String? catalogUrl;
  final bool isDownloaded;
  final int downloadedBytes;
  final DateTime? fetchedAt;

  const ChapterItem({
    required this.id,
    required this.title,
    required this.url,
    required this.order,
    this.pages = const [],
    this.prevChapterUrl,
    this.nextChapterUrl,
    this.catalogUrl,
    this.isDownloaded = false,
    this.downloadedBytes = 0,
    this.fetchedAt,
  });

  ChapterItem copyWith({
    String? id,
    String? title,
    String? url,
    int? order,
    List<ComicPage>? pages,
    String? prevChapterUrl,
    String? nextChapterUrl,
    String? catalogUrl,
    bool? isDownloaded,
    int? downloadedBytes,
    DateTime? fetchedAt,
  }) {
    return ChapterItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      order: order ?? this.order,
      pages: pages ?? this.pages,
      prevChapterUrl: prevChapterUrl ?? this.prevChapterUrl,
      nextChapterUrl: nextChapterUrl ?? this.nextChapterUrl,
      catalogUrl: catalogUrl ?? this.catalogUrl,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      fetchedAt: fetchedAt ?? this.fetchedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'order': order,
        'pages': pages.map((p) => p.toJson()).toList(),
        'prevChapterUrl': prevChapterUrl,
        'nextChapterUrl': nextChapterUrl,
        'catalogUrl': catalogUrl,
        'isDownloaded': isDownloaded,
        'downloadedBytes': downloadedBytes,
        'fetchedAt': fetchedAt?.toIso8601String(),
      };

  factory ChapterItem.fromJson(Map<String, dynamic> json) {
    return ChapterItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '未命名章節',
      url: json['url'] as String? ?? '',
      order: (json['order'] as num?)?.toInt() ?? 0,
      pages: (json['pages'] as List<dynamic>?)
              ?.map((e) => ComicPage.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      prevChapterUrl: json['prevChapterUrl'] as String?,
      nextChapterUrl: json['nextChapterUrl'] as String?,
      catalogUrl: json['catalogUrl'] as String?,
      isDownloaded: json['isDownloaded'] as bool? ?? false,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      fetchedAt: json['fetchedAt'] != null
          ? DateTime.tryParse(json['fetchedAt'] as String)
          : null,
    );
  }
}

class Comic {
  final String id;
  final String title;
  final String sourceUrl;
  final String coverUrl;
  final String? localCoverPath;
  final String author;
  final String description;
  final List<ChapterItem> chapters;
  final bool isBookmarked;
  final bool isDemo;
  final String? lastReadChapterId;
  final int lastReadPage;
  final int lastReadTotalPages;
  final DateTime addedAt;
  final DateTime? lastReadAt;
  final DateTime? updatedAt;

  const Comic({
    required this.id,
    required this.title,
    required this.sourceUrl,
    this.coverUrl = '',
    this.localCoverPath,
    this.author = '',
    this.description = '',
    this.chapters = const [],
    this.isBookmarked = true,
    this.isDemo = false,
    this.lastReadChapterId,
    this.lastReadPage = 0,
    this.lastReadTotalPages = 0,
    required this.addedAt,
    this.lastReadAt,
    this.updatedAt,
  });

  int get downloadedChapterCount =>
      chapters.where((chapter) => chapter.isDownloaded).length;

  double get readProgressRatio {
    if (lastReadTotalPages <= 0) return 0;
    return ((lastReadPage + 1) / lastReadTotalPages).clamp(0.0, 1.0);
  }

  String get sourceHost {
    if (isDemo) return '內建示範';
    final uri = Uri.tryParse(sourceUrl);
    return (uri != null && uri.host.isNotEmpty) ? uri.host : sourceUrl;
  }

  ChapterItem? findChapterById(String? chapterId) {
    if (chapterId == null) return null;
    for (final chapter in chapters) {
      if (chapter.id == chapterId) return chapter;
    }
    return null;
  }

  Comic copyWith({
    String? id,
    String? title,
    String? sourceUrl,
    String? coverUrl,
    String? localCoverPath,
    String? author,
    String? description,
    List<ChapterItem>? chapters,
    bool? isBookmarked,
    bool? isDemo,
    String? lastReadChapterId,
    int? lastReadPage,
    int? lastReadTotalPages,
    DateTime? addedAt,
    DateTime? lastReadAt,
    DateTime? updatedAt,
  }) {
    return Comic(
      id: id ?? this.id,
      title: title ?? this.title,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      coverUrl: coverUrl ?? this.coverUrl,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      author: author ?? this.author,
      description: description ?? this.description,
      chapters: chapters ?? this.chapters,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      isDemo: isDemo ?? this.isDemo,
      lastReadChapterId: lastReadChapterId ?? this.lastReadChapterId,
      lastReadPage: lastReadPage ?? this.lastReadPage,
      lastReadTotalPages: lastReadTotalPages ?? this.lastReadTotalPages,
      addedAt: addedAt ?? this.addedAt,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'sourceUrl': sourceUrl,
        'coverUrl': coverUrl,
        'localCoverPath': localCoverPath,
        'author': author,
        'description': description,
        'chapters': chapters.map((c) => c.toJson()).toList(),
        'isBookmarked': isBookmarked,
        'isDemo': isDemo,
        'lastReadChapterId': lastReadChapterId,
        'lastReadPage': lastReadPage,
        'lastReadTotalPages': lastReadTotalPages,
        'addedAt': addedAt.toIso8601String(),
        'lastReadAt': lastReadAt?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory Comic.fromJson(Map<String, dynamic> json) {
    return Comic(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '未命名作品',
      sourceUrl: json['sourceUrl'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      localCoverPath: json['localCoverPath'] as String?,
      author: json['author'] as String? ?? '',
      description: json['description'] as String? ?? '',
      chapters: (json['chapters'] as List<dynamic>?)
              ?.map((e) => ChapterItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      isBookmarked: json['isBookmarked'] as bool? ?? true,
      isDemo: json['isDemo'] as bool? ?? false,
      lastReadChapterId: json['lastReadChapterId'] as String?,
      lastReadPage: (json['lastReadPage'] as num?)?.toInt() ?? 0,
      lastReadTotalPages: (json['lastReadTotalPages'] as num?)?.toInt() ?? 0,
      addedAt: DateTime.tryParse(json['addedAt'] as String? ?? '') ??
          DateTime.now(),
      lastReadAt: json['lastReadAt'] != null
          ? DateTime.tryParse(json['lastReadAt'] as String)
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String)
          : null,
    );
  }
}

class ParseResult {
  final String url;
  final String title;
  final String coverUrl;
  final String author;
  final String description;
  final ParsedPageType pageType;
  final List<ComicPage> pages;
  final List<ChapterItem> chapters;
  final String? prevChapterUrl;
  final String? nextChapterUrl;
  final String? catalogUrl;
  final int filteredOutCount;
  final List<String> diagnostics;

  const ParseResult({
    required this.url,
    required this.title,
    this.coverUrl = '',
    this.author = '',
    this.description = '',
    required this.pageType,
    this.pages = const [],
    this.chapters = const [],
    this.prevChapterUrl,
    this.nextChapterUrl,
    this.catalogUrl,
    this.filteredOutCount = 0,
    this.diagnostics = const [],
  });
}
