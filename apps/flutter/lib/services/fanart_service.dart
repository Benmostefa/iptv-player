import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Fanart.tv : logos transparents et fonds d'écran en haute qualité.
/// Clé gratuite à créer sur https://fanart.tv/get-an-api-key/
class FanartService {
  FanartService._();
  static final FanartService instance = FanartService._();

  static const _prefKey = 'fanart_api_key';
  String? _key;
  bool _loaded = false;
  final http.Client _client = http.Client();
  final Map<String, Future<Map<String, dynamic>?>> _cache = {};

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
    final clean = key?.trim();
    if (clean == null || clean.isEmpty) {
      await prefs.remove(_prefKey);
      _key = null;
    } else {
      await prefs.setString(_prefKey, clean);
      _key = clean;
    }
    _loaded = true;
    _cache.clear();
  }

  /// Vérifie une clé (avec un film connu : Avatar).
  Future<bool> testKey(String key) async {
    try {
      final res = await _client
          .get(Uri.parse('https://webservice.fanart.tv/v3/movies/19995?api_key=${key.trim()}'))
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> _fetch(String path) async {
    final key = await getApiKey();
    if (key == null) return null;
    return _cache[path] ??= () async {
      try {
        final res = await _client
            .get(Uri.parse('https://webservice.fanart.tv/v3/$path?api_key=$key'))
            .timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) return null;
        final data = json.decode(utf8.decode(res.bodyBytes));
        return data is Map<String, dynamic> ? data : null;
      } catch (_) {
        return null;
      }
    }();
  }

  /// Meilleure image d'une liste : français, puis anglais, puis sans texte,
  /// puis la plus aimée.
  static String? _best(dynamic list, {bool preferNoText = false}) {
    if (list is! List || list.isEmpty) return null;
    final items = list.whereType<Map>().toList();
    int score(Map m) {
      final lang = m['lang'] as String? ?? '';
      final likes = int.tryParse('${m['likes'] ?? 0}') ?? 0;
      final l = preferNoText
          ? (lang == '00' || lang.isEmpty ? 1000 : lang == 'fr' ? 500 : lang == 'en' ? 300 : 0)
          : (lang == 'fr' ? 1000 : lang == 'en' ? 500 : lang == '00' ? 100 : 0);
      return l + likes;
    }

    items.sort((a, b) => score(b).compareTo(score(a)));
    return items.first['url'] as String?;
  }

  /// Logo transparent d'un film (identifiant TMDB).
  Future<String?> movieLogo(int tmdbId) async {
    final d = await _fetch('movies/$tmdbId');
    return _best(d?['hdmovielogo']) ?? _best(d?['movielogo']);
  }

  /// Fond d'écran haute qualité d'un film (sans texte).
  Future<String?> movieBackground(int tmdbId) async {
    final d = await _fetch('movies/$tmdbId');
    return _best(d?['moviebackground'], preferNoText: true);
  }

  /// Logo d'une série (identifiant TVDB).
  Future<String?> showLogo(int tvdbId) async {
    final d = await _fetch('tv/$tvdbId');
    return _best(d?['hdtvlogo']) ?? _best(d?['clearlogo']);
  }

  Future<String?> showBackground(int tvdbId) async {
    final d = await _fetch('tv/$tvdbId');
    return _best(d?['showbackground'], preferNoText: true);
  }
}
