class HistoryEntry {
  final String comicId;
  final String comicTitle;
  final String coverUrl;
  final String? localCoverPath;
  final String chapterId;
  final String chapterTitle;
  final String chapterUrl;
  final int pageIndex;
  final int totalPages;
  final DateTime readAt;

  const HistoryEntry({
    required this.comicId,
    required this.comicTitle,
    this.coverUrl = '',
    this.localCoverPath,
    required this.chapterId,
    required this.chapterTitle,
    required this.chapterUrl,
    required this.pageIndex,
    required this.totalPages,
    required this.readAt,
  });

  double get progress =>
      totalPages <= 0 ? 0 : ((pageIndex + 1) / totalPages).clamp(0.0, 1.0);

  Map<String, dynamic> toJson() => {
        'comicId': comicId,
        'comicTitle': comicTitle,
        'coverUrl': coverUrl,
        'localCoverPath': localCoverPath,
        'chapterId': chapterId,
        'chapterTitle': chapterTitle,
        'chapterUrl': chapterUrl,
        'pageIndex': pageIndex,
        'totalPages': totalPages,
        'readAt': readAt.toIso8601String(),
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    return HistoryEntry(
      comicId: json['comicId'] as String? ?? '',
      comicTitle: json['comicTitle'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      localCoverPath: json['localCoverPath'] as String?,
      chapterId: json['chapterId'] as String? ?? '',
      chapterTitle: json['chapterTitle'] as String? ?? '',
      chapterUrl: json['chapterUrl'] as String? ?? '',
      pageIndex: (json['pageIndex'] as num?)?.toInt() ?? 0,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
      readAt: DateTime.tryParse(json['readAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
