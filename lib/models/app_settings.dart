import 'package:material_ui/material_ui.dart';

enum ReadingMode {
  webtoon('條漫直向', 'Webtoon 連續垂直捲動'),
  mangaRtl('日漫右→左', '向右翻往上一頁、向左翻往下一頁'),
  mangaLtr('翻頁左→右', '向左翻往上一頁、向右翻往下一頁');

  final String label;
  final String description;
  const ReadingMode(this.label, this.description);
}

enum ReaderBackground {
  pureBlack('純黑', Color(0xFF000000), Colors.white70),
  charcoal('深灰', Color(0xFF14171D), Colors.white70),
  warmPaper('暖紙', Color(0xFFF1ECE1), Color(0xFF3E3A32));

  final String label;
  final Color color;
  final Color textColor;
  const ReaderBackground(this.label, this.color, this.textColor);
}

enum UserAgentPreset {
  mobile('行動版瀏覽器'),
  desktop('桌面版瀏覽器'),
  custom('自訂');

  final String label;
  const UserAgentPreset(this.label);
}

class AppSettings {
  static const String mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/135.0.0.0 Mobile Safari/537.36';
  static const String desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/135.0.0.0 Safari/537.36';

  final ReadingMode defaultReadingMode;
  final ReaderBackground readerBackground;
  final ThemeMode themeMode;
  final int prefetchAheadCount;
  final bool sendRefererHeader;
  final bool fallbackWithoutReferer;
  final UserAgentPreset userAgentPreset;
  final String customUserAgent;
  final bool enableProxy;
  final String proxyTemplate;
  final bool fallbackToProxy;
  final int minImageDimension;
  final bool excludeGifAndSvg;
  final List<String> blockedKeywords;
  final bool autoLoadNextChapter;
  final bool keepScreenOnHint;

  const AppSettings({
    this.defaultReadingMode = ReadingMode.webtoon,
    this.readerBackground = ReaderBackground.pureBlack,
    this.themeMode = ThemeMode.system,
    this.prefetchAheadCount = 4,
    this.sendRefererHeader = true,
    this.fallbackWithoutReferer = true,
    this.userAgentPreset = UserAgentPreset.mobile,
    this.customUserAgent = '',
    this.enableProxy = false,
    this.proxyTemplate = '',
    this.fallbackToProxy = true,
    this.minImageDimension = 180,
    this.excludeGifAndSvg = true,
    this.blockedKeywords = const [
      'logo',
      'icon',
      'favicon',
      'avatar',
      'banner',
      'button',
      'loading',
      'spinner',
      'placeholder',
      'badge',
      'emoji',
      'ads',
      'advert',
      'pixel',
      'tracking',
      'analytics',
    ],
    this.autoLoadNextChapter = false,
    this.keepScreenOnHint = true,
  });

  String get effectiveUserAgent {
    switch (userAgentPreset) {
      case UserAgentPreset.mobile:
        return mobileUserAgent;
      case UserAgentPreset.desktop:
        return desktopUserAgent;
      case UserAgentPreset.custom:
        final trimmed = customUserAgent.trim();
        return trimmed.isEmpty ? mobileUserAgent : trimmed;
    }
  }

  bool get hasValidProxyTemplate {
    final trimmed = proxyTemplate.trim();
    if (trimmed.isEmpty) return false;
    final sample = trimmed.replaceAll('{url}', 'https://example.com/a.jpg')
        .replaceAll('{referer}', 'https://example.com/');
    final uri = Uri.tryParse(sample);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  AppSettings copyWith({
    ReadingMode? defaultReadingMode,
    ReaderBackground? readerBackground,
    ThemeMode? themeMode,
    int? prefetchAheadCount,
    bool? sendRefererHeader,
    bool? fallbackWithoutReferer,
    UserAgentPreset? userAgentPreset,
    String? customUserAgent,
    bool? enableProxy,
    String? proxyTemplate,
    bool? fallbackToProxy,
    int? minImageDimension,
    bool? excludeGifAndSvg,
    List<String>? blockedKeywords,
    bool? autoLoadNextChapter,
    bool? keepScreenOnHint,
  }) {
    return AppSettings(
      defaultReadingMode: defaultReadingMode ?? this.defaultReadingMode,
      readerBackground: readerBackground ?? this.readerBackground,
      themeMode: themeMode ?? this.themeMode,
      prefetchAheadCount: prefetchAheadCount ?? this.prefetchAheadCount,
      sendRefererHeader: sendRefererHeader ?? this.sendRefererHeader,
      fallbackWithoutReferer:
          fallbackWithoutReferer ?? this.fallbackWithoutReferer,
      userAgentPreset: userAgentPreset ?? this.userAgentPreset,
      customUserAgent: customUserAgent ?? this.customUserAgent,
      enableProxy: enableProxy ?? this.enableProxy,
      proxyTemplate: proxyTemplate ?? this.proxyTemplate,
      fallbackToProxy: fallbackToProxy ?? this.fallbackToProxy,
      minImageDimension: minImageDimension ?? this.minImageDimension,
      excludeGifAndSvg: excludeGifAndSvg ?? this.excludeGifAndSvg,
      blockedKeywords: blockedKeywords ?? this.blockedKeywords,
      autoLoadNextChapter: autoLoadNextChapter ?? this.autoLoadNextChapter,
      keepScreenOnHint: keepScreenOnHint ?? this.keepScreenOnHint,
    );
  }

  Map<String, dynamic> toJson() => {
        'defaultReadingMode': defaultReadingMode.name,
        'readerBackground': readerBackground.name,
        'themeMode': themeMode.name,
        'prefetchAheadCount': prefetchAheadCount,
        'sendRefererHeader': sendRefererHeader,
        'fallbackWithoutReferer': fallbackWithoutReferer,
        'userAgentPreset': userAgentPreset.name,
        'customUserAgent': customUserAgent,
        'enableProxy': enableProxy,
        'proxyTemplate': proxyTemplate,
        'fallbackToProxy': fallbackToProxy,
        'minImageDimension': minImageDimension,
        'excludeGifAndSvg': excludeGifAndSvg,
        'blockedKeywords': blockedKeywords,
        'autoLoadNextChapter': autoLoadNextChapter,
        'keepScreenOnHint': keepScreenOnHint,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      defaultReadingMode: ReadingMode.values.firstWhere(
        (e) => e.name == json['defaultReadingMode'],
        orElse: () => ReadingMode.webtoon,
      ),
      readerBackground: ReaderBackground.values.firstWhere(
        (e) => e.name == json['readerBackground'],
        orElse: () => ReaderBackground.pureBlack,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (e) => e.name == json['themeMode'],
        orElse: () => ThemeMode.system,
      ),
      prefetchAheadCount:
          ((json['prefetchAheadCount'] as num?)?.toInt() ?? 4).clamp(1, 10),
      sendRefererHeader: json['sendRefererHeader'] as bool? ?? true,
      fallbackWithoutReferer: json['fallbackWithoutReferer'] as bool? ?? true,
      userAgentPreset: UserAgentPreset.values.firstWhere(
        (e) => e.name == json['userAgentPreset'],
        orElse: () => UserAgentPreset.mobile,
      ),
      customUserAgent: json['customUserAgent'] as String? ?? '',
      enableProxy: json['enableProxy'] as bool? ?? false,
      proxyTemplate: json['proxyTemplate'] as String? ?? '',
      fallbackToProxy: json['fallbackToProxy'] as bool? ?? true,
      minImageDimension:
          ((json['minImageDimension'] as num?)?.toInt() ?? 180).clamp(0, 1200),
      excludeGifAndSvg: json['excludeGifAndSvg'] as bool? ?? true,
      blockedKeywords: (json['blockedKeywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const AppSettings().blockedKeywords,
      autoLoadNextChapter: json['autoLoadNextChapter'] as bool? ?? false,
      keepScreenOnHint: json['keepScreenOnHint'] as bool? ?? true,
    );
  }
}
