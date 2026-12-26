import 'dart:convert';
import 'package:crypto/crypto.dart';

class IdUtil {
  static String hashId(String input) {
    final digest = sha1.convert(utf8.encode(input.trim()));
    return digest.toString().substring(0, 16);
  }

  static String? normalizeHttpUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('//')) {
      trimmed = 'https:$trimmed';
    } else if (!trimmed.contains('://')) {
      trimmed = 'https://$trimmed';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return null;
    }

    return uri.removeFragment().toString();
  }

  static bool isLocalDemoUrl(String url) => url.startsWith('demo://');

  static bool isSupportedContentUrl(String url) {
    if (isLocalDemoUrl(url)) return true;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  static String resolveUrl(String baseUrl, String candidate) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('data:') ||
        trimmed.startsWith('javascript:') ||
        trimmed.startsWith('mailto:') ||
        trimmed.startsWith('tel:') ||
        trimmed.startsWith('#')) {
      return '';
    }
    if (trimmed.startsWith('//')) {
      final baseUri = Uri.tryParse(baseUrl);
      final scheme = (baseUri != null && baseUri.hasScheme)
          ? baseUri.scheme
          : 'https';
      return '$scheme:$trimmed';
    }

    final baseUri = Uri.tryParse(baseUrl);
    if (baseUri == null) return trimmed;
    try {
      final resolved = baseUri.resolve(trimmed);
      final scheme = resolved.scheme.toLowerCase();
      if (scheme != 'http' && scheme != 'https') return '';
      return resolved.removeFragment().toString();
    } catch (_) {
      return '';
    }
  }

  static String originOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '';
    final port = uri.hasPort &&
            !((uri.scheme == 'http' && uri.port == 80) ||
                (uri.scheme == 'https' && uri.port == 443))
        ? ':${uri.port}'
        : '';
    return '${uri.scheme}://${uri.host}$port';
  }

  static String sanitizeFileName(String input, {String fallback = 'comic'}) {
    final cleaned = input
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 64 ? cleaned.substring(0, 64).trim() : cleaned;
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
