import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';
import '../models/comic.dart';
import '../models/reading_history.dart';

class StorageService {
  static const String _keyComics = 'mangaflow_comics_v1';
  static const String _keyHistory = 'mangaflow_history_v1';
  static const String _keySettings = 'mangaflow_settings_v1';
  static const String _keyRecentUrls = 'mangaflow_recent_urls_v1';

  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  Future<SharedPreferences> _ensurePrefs() async {
    if (_prefs == null) await init();
    return _prefs!;
  }

  Future<List<Comic>> loadComics() async {
    final prefs = await _ensurePrefs();
    final raw = prefs.getString(_keyComics);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => Comic.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveComics(List<Comic> comics) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(
      _keyComics,
      jsonEncode(comics.map((c) => c.toJson()).toList()),
    );
  }

  Future<List<HistoryEntry>> loadHistory() async {
    final prefs = await _ensurePrefs();
    final raw = prefs.getString(_keyHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => HistoryEntry.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<HistoryEntry> entries) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(
      _keyHistory,
      jsonEncode(entries.take(100).map((e) => e.toJson()).toList()),
    );
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await _ensurePrefs();
    final raw = prefs.getString(_keySettings);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return AppSettings.fromJson(decoded);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(_keySettings, jsonEncode(settings.toJson()));
  }

  Future<List<String>> loadRecentUrls() async {
    final prefs = await _ensurePrefs();
    return prefs.getStringList(_keyRecentUrls) ?? const [];
  }

  Future<void> saveRecentUrls(List<String> urls) async {
    final prefs = await _ensurePrefs();
    await prefs.setStringList(_keyRecentUrls, urls.take(12).toList());
  }
}
