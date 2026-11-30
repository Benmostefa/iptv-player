import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Note IMDb via OMDb (clé gratuite sur omdbapi.com).
class OmdbService {
  OmdbService._();
  static final OmdbService instance = OmdbService._();

  static const _prefKey = 'omdb_api_key';
  String? _key;
  bool _loaded = false;
  final Map<String, String?> _cache = {};

  Future<String?> getApiKey() async {
    if (!_loaded) {
      final prefs = await SharedPreferences.getInstance();
      _key = prefs.getString(_prefKey);
      _loaded = true;
    }
    return (_key == null || _key!.trim().isEmpty) ? null : _key!.trim();
  }

  Future<void> setApiKey(String? key) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = key?.trim() ?? '';
    if (clean.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, clean);
    }
    _key = clean;
    _loaded = true;
    _cache.clear();
  }

  Future<Map<String, dynamic>?> _query(String imdbId, String key) async {
    try {
      final uri = Uri.parse('https://www.omdbapi.com/').replace(
        queryParameters: {'i': imdbId, 'apikey': key},
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final data = json.decode(res.body);
      return data is Map<String, dynamic> ? data : null;
    } catch (_) {
      return null;
    }
  }

  /// Vérifie une clé avec un film connu.
  Future<bool> testKey(String key) async {
    final data = await _query('tt0111161', key.trim());
    return data != null && data['Response'] == 'True';
  }

  /// Note IMDb ("8.7") ou null.
  Future<String?> imdbRating(String? imdbId) async {
    if (imdbId == null || imdbId.isEmpty) return null;
    if (_cache.containsKey(imdbId)) return _cache[imdbId];
    final key = await getApiKey();
    if (key == null) return null;
    final data = await _query(imdbId, key);
    final r = data?['imdbRating'];
    final rating = (r is String && r != 'N/A') ? r : null;
    _cache[imdbId] = rating;
    return rating;
  }

  final Map<String, String?> _awardsCache = {};

  /// Texte des récompenses OMDb ("Won 59 Primetime Emmys. 400 wins...").
  Future<String?> awardsText(String? imdbId) async {
    if (imdbId == null || imdbId.isEmpty) return null;
    if (_awardsCache.containsKey(imdbId)) return _awardsCache[imdbId];
    final key = await getApiKey();
    if (key == null) return null;
    final data = await _query(imdbId, key);
    final a = data?['Awards'];
    final text = (a is String && a != 'N/A') ? a : null;
    _awardsCache[imdbId] = text;
    return text;
  }

  /// Nombre d'Emmys (séries) ou d'Oscars (films) gagnés, ou null.
  Future<int?> wins(String? imdbId, {required bool isTv}) async {
    final text = await awardsText(imdbId);
    if (text == null) return null;
    final re = isTv
        ? RegExp(r'Won (\d+) Primetime Emmys?', caseSensitive: false)
        : RegExp(r'Won (\d+) Oscars?', caseSensitive: false);
    final m = re.firstMatch(text);
    return m == null ? null : int.tryParse(m.group(1)!);
  }
}
