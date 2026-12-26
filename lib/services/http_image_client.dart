import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/app_settings.dart';
import 'id_util.dart';

class FetchedHtmlResponse {
  final String finalUrl;
  final String body;
  final String contentType;
  final int statusCode;
  final bool isDirectImage;

  const FetchedHtmlResponse({
    required this.finalUrl,
    required this.body,
    required this.contentType,
    required this.statusCode,
    this.isDirectImage = false,
  });
}

class FetchedImageBytes {
  final Uint8List bytes;
  final String contentType;
  final String extension;
  final String usedStrategy;

  const FetchedImageBytes({
    required this.bytes,
    required this.contentType,
    required this.extension,
    required this.usedStrategy,
  });
}

class ImageFetchException implements Exception {
  final String message;
  const ImageFetchException(this.message);

  @override
  String toString() => message;
}

class HttpImageClient {
  final http.Client _client;
  final Duration timeout;

  HttpImageClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  String buildProxyUrl({
    required String template,
    required String targetUrl,
    String referer = '',
  }) {
    final trimmed = template.trim();
    if (trimmed.isEmpty) return targetUrl;

    var result = trimmed;
    final encodedUrl = Uri.encodeComponent(targetUrl);
    final encodedReferer = Uri.encodeComponent(referer);

    if (result.contains('{encodedUrl}')) {
      result = result.replaceAll('{encodedUrl}', encodedUrl);
    }
    if (result.contains('{url}')) {
      result = result.replaceAll('{url}', encodedUrl);
    }
    if (result.contains('{encodedReferer}')) {
      result = result.replaceAll('{encodedReferer}', encodedReferer);
    }
    if (result.contains('{referer}')) {
      result = result.replaceAll('{referer}', encodedReferer);
    }

    if (!trimmed.contains('{url}') && !trimmed.contains('{encodedUrl}')) {
      final sep = result.endsWith('/') || result.endsWith('=') || result.endsWith('?')
          ? ''
          : (result.contains('?') ? '&url=' : '?url=');
      result = '$result$sep$encodedUrl';
    }
    return result;
  }

  Map<String, String> buildPageHeaders({
    required AppSettings settings,
    String? referer,
    bool includeReferer = true,
  }) {
    final headers = <String, String>{
      'User-Agent': settings.effectiveUserAgent,
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'zh-TW,zh;q=0.9,ja;q=0.8,en;q=0.7',
    };
    if (includeReferer && referer != null && referer.isNotEmpty) {
      headers['Referer'] = referer;
      final origin = IdUtil.originOf(referer);
      if (origin.isNotEmpty) headers['Origin'] = origin;
    }
    return headers;
  }

  Map<String, String> buildImageHeaders({
    required AppSettings settings,
    required String referer,
    bool includeReferer = true,
  }) {
    final headers = <String, String>{
      'User-Agent': settings.effectiveUserAgent,
      'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
      'Accept-Language': 'zh-TW,zh;q=0.9,ja;q=0.8,en;q=0.7',
    };
    if (includeReferer && referer.isNotEmpty && !IdUtil.isLocalDemoUrl(referer)) {
      headers['Referer'] = referer;
      final origin = IdUtil.originOf(referer);
      if (origin.isNotEmpty) headers['Origin'] = origin;
    }
    return headers;
  }

  Future<FetchedHtmlResponse> fetchPageHtml({
    required String rawUrl,
    required AppSettings settings,
    String? referer,
  }) async {
    final normalized = IdUtil.normalizeHttpUrl(rawUrl);
    if (normalized == null) {
      throw const ImageFetchException('網址格式不正確，請輸入 http:// 或 https:// 網址');
    }

    final uri = Uri.parse(normalized);
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: buildPageHeaders(
              settings: settings,
              referer: referer ?? normalized,
              includeReferer: referer != null && settings.sendRefererHeader,
            ),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ImageFetchException('連線逾時，請檢查網路狀態或目標網站是否可連線');
    } on SocketException catch (e) {
      throw ImageFetchException('無法連線至網站（${e.message}）');
    } catch (e) {
      throw ImageFetchException('抓取網頁失敗：$e');
    }

    if (response.statusCode == 403) {
      throw const ImageFetchException('目標網站回傳 403（拒絕存取或防盜鏈限制），請嘗試切換 User-Agent 或設定代理伺服器');
    }
    if (response.statusCode == 404) {
      throw const ImageFetchException('找不到頁面（404），請確認網址是否正確');
    }
    if (response.statusCode < 200 || response.statusCode >= 400) {
      throw ImageFetchException('網站回傳錯誤狀態碼 HTTP ${response.statusCode}');
    }

    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    final finalUrl = response.request?.url.toString() ?? normalized;

    if (contentType.startsWith('image/')) {
      return FetchedHtmlResponse(
        finalUrl: finalUrl,
        body: '',
        contentType: contentType,
        statusCode: response.statusCode,
        isDirectImage: true,
      );
    }

    final body = _decodeHtmlBody(response.bodyBytes, contentType);
    return FetchedHtmlResponse(
      finalUrl: finalUrl,
      body: body,
      contentType: contentType,
      statusCode: response.statusCode,
    );
  }

  Future<FetchedImageBytes> fetchImageBytes({
    required String imageUrl,
    required String referer,
    required AppSettings settings,
  }) async {
    final normalized = IdUtil.normalizeHttpUrl(imageUrl);
    if (normalized == null) {
      throw const ImageFetchException('無效的圖片網址');
    }

    final attempts = <_ImageAttempt>[];

    if (settings.enableProxy && settings.hasValidProxyTemplate) {
      attempts.add(_ImageAttempt(
        label: '代理轉發',
        url: buildProxyUrl(
          template: settings.proxyTemplate,
          targetUrl: normalized,
          referer: referer,
        ),
        includeReferer: false,
      ));
    }

    if (settings.sendRefererHeader) {
      attempts.add(_ImageAttempt(
        label: '直連＋Referer',
        url: normalized,
        includeReferer: true,
      ));
    }

    if (!settings.sendRefererHeader || settings.fallbackWithoutReferer) {
      attempts.add(_ImageAttempt(
        label: '直連無 Referer',
        url: normalized,
        includeReferer: false,
      ));
    }

    if (!settings.enableProxy &&
        settings.fallbackToProxy &&
        settings.hasValidProxyTemplate) {
      attempts.add(_ImageAttempt(
        label: '備援代理',
        url: buildProxyUrl(
          template: settings.proxyTemplate,
          targetUrl: normalized,
          referer: referer,
        ),
        includeReferer: false,
      ));
    }

    String lastError = '未知錯誤';
    for (final attempt in attempts) {
      try {
        final uri = Uri.parse(attempt.url);
        final response = await _client
            .get(
              uri,
              headers: buildImageHeaders(
                settings: settings,
                referer: referer,
                includeReferer: attempt.includeReferer,
              ),
            )
            .timeout(timeout);

        if (response.statusCode != 200) {
          lastError = 'HTTP ${response.statusCode}（${attempt.label}）';
          continue;
        }

        final bytes = response.bodyBytes;
        final contentType =
            (response.headers['content-type'] ?? '').toLowerCase();

        final ext = detectImageExtension(bytes, contentType, normalized);
        if (ext == null) {
          lastError = '回傳內容並非有效圖片（${attempt.label}）';
          continue;
        }

        return FetchedImageBytes(
          bytes: bytes,
          contentType: contentType.isEmpty ? 'image/$ext' : contentType,
          extension: ext,
          usedStrategy: attempt.label,
        );
      } on TimeoutException {
        lastError = '圖片下載逾時（${attempt.label}）';
      } on SocketException catch (e) {
        lastError = '網路連線錯誤：${e.message}';
      } catch (e) {
        lastError = '$e';
      }
    }

    throw ImageFetchException(lastError);
  }

  Future<String> testProxyConnection({
    required AppSettings settings,
    required String testUrl,
  }) async {
    if (!settings.hasValidProxyTemplate) {
      return '代理 URL 範本格式無效，請包含 http:// 或 https:// 與 {url}';
    }
    final normalized = IdUtil.normalizeHttpUrl(testUrl);
    if (normalized == null) {
      return '測試網址格式無效';
    }
    final proxyUrl = buildProxyUrl(
      template: settings.proxyTemplate,
      targetUrl: normalized,
      referer: IdUtil.originOf(normalized),
    );
    try {
      final response = await _client
          .head(
            Uri.parse(proxyUrl),
            headers: {'User-Agent': settings.effectiveUserAgent},
          )
          .timeout(const Duration(seconds: 10));
      return '代理伺服器回應：HTTP ${response.statusCode}\n實際請求：$proxyUrl';
    } catch (e) {
      return '代理連線測試失敗：$e';
    }
  }

  String _decodeHtmlBody(Uint8List bytes, String contentType) {
    if (contentType.contains('utf-8') || contentType.contains('utf8')) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    // Try UTF-8 first; manga sites in Traditional/Simplified Chinese mostly use UTF-8.
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      return latin1.decode(bytes, allowInvalid: true);
    }
  }

  static String? detectImageExtension(
    Uint8List bytes,
    String contentType,
    String url,
  ) {
    if (bytes.length < 12) return null;

    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'jpg';
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'png';
    }
    // GIF: GIF87a / GIF89a
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return 'gif';
    }
    // WEBP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    // BMP: BM
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return 'bmp';
    }
    // AVIF: ....ftypavif / ftypavis
    if (bytes.length >= 12 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      final brand = String.fromCharCodes(bytes.sublist(8, 12));
      if (brand == 'avif' || brand == 'avis' || brand == 'mif1') {
        return 'avif';
      }
    }

    if (contentType.startsWith('image/')) {
      final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
      if (path.endsWith('.webp')) return 'webp';
      if (path.endsWith('.png')) return 'png';
      if (path.endsWith('.avif')) return 'avif';
      if (path.endsWith('.gif')) return 'gif';
      return 'jpg';
    }

    return null;
  }

  void dispose() {
    _client.close();
  }
}

class _ImageAttempt {
  final String label;
  final String url;
  final bool includeReferer;

  const _ImageAttempt({
    required this.label,
    required this.url,
    required this.includeReferer,
  });
}
