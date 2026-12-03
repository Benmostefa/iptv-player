import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:another_iptv_player/services/fanart_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Acteur / membre de l'équipe d'un film.
class TmdbPerson {
  final int id;
  final String name;
  final String? role;
  final String? photoUrl;
  final String? department;

  TmdbPerson({
    required this.id,
    required this.name,
    this.role,
    this.photoUrl,
    this.department,
  });
}

/// Fiche d'un film ou d'une série sur TMDB.
class TmdbDetails {
  final int id;
  final bool isTv;
  final String title;
  final String? originalTitle;
  final String? overview;
  final double voteAverage;
  final int voteCount;
  final String? releaseDate;
  final int? runtimeMinutes;
  final List<String> genres;
  final String? posterUrl;
  final String? backdropUrl;
  final List<TmdbPerson> cast;
  final List<String> directors;
  final String? trailerKey;

  /// Vrai si la bande-annonce est dans la langue de l'appli (VF).
  final bool trailerIsLocal;
  final List<String> composers;
  final List<TmdbCompany> companies;
  final int? collectionId;
  final String? collectionName;
  final String? imdbId;

  TmdbDetails({
    required this.id,
    required this.isTv,
    required this.title,
    this.originalTitle,
    this.overview,
    required this.voteAverage,
    required this.voteCount,
    this.releaseDate,
    this.runtimeMinutes,
    required this.genres,
    this.posterUrl,
    this.backdropUrl,
    required this.cast,
    required this.directors,
    this.trailerKey,
    this.trailerIsLocal = false,
    this.composers = const [],
    this.companies = const [],
    this.collectionId,
    this.collectionName,
    this.imdbId,
  });

  String? get year =>
      (releaseDate != null && releaseDate!.length >= 4) ? releaseDate!.substring(0, 4) : null;

  String get pageUrl =>
      'https://www.themoviedb.org/${isTv ? 'tv' : 'movie'}/$id';
}

/// Studio / chaîne.
class TmdbCompany {
  final int id;
  final String name;
  final String? logoUrl;
  const TmdbCompany({required this.id, required this.name, this.logoUrl});
}

/// Film ou série d'une liste TMDB (tendances, classement, saga...).
class TmdbItem {
  final int id;
  final bool isTv;
  final String title;
  final String? originalTitle;
  final String? date;
  final String? posterUrl;
  final String? backdropUrl;
  final String? overview;
  final double vote;
  final String? originalLanguage;

  const TmdbItem({
    required this.id,
    required this.isTv,
    required this.title,
    this.originalTitle,
    this.date,
    this.posterUrl,
    this.backdropUrl,
    this.overview,
    this.vote = 0,
    this.originalLanguage,
  });

  String? get year =>
      (date != null && date!.length >= 4) ? date!.substring(0, 4) : null;
}

/// Œuvre dans la filmographie d'un acteur.
class TmdbCredit {
  final int id;
  final bool isTv;
  final String title;
  final String? originalTitle;
  final String? year;
  final String? posterUrl;
  final String? character;
  final double popularity;
  final String? originalLanguage;

  TmdbCredit({
    required this.id,
    required this.isTv,
    required this.title,
    this.originalTitle,
    this.year,
    this.posterUrl,
    this.character,
    required this.popularity,
    this.originalLanguage,
  });
}

/// Accès à l'API gratuite de The Movie Database (themoviedb.org) pour
/// récupérer résumé, note, acteurs et filmographies.
/// Nécessite une clé API gratuite, saisie dans les réglages.
class TmdbService {
  TmdbService._();
  static final TmdbService instance = TmdbService._();

  static const _prefKey = 'tmdb_api_key';
  static const _base = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p';

  String? _apiKey;
  bool _loaded = false;
  String language = 'fr-FR';

  final Map<String, TmdbDetails?> _detailsCache = {};

  Future<String?> getApiKey() async {
    if (!_loaded) {
      final prefs = await SharedPreferences.getInstance();
      _apiKey = prefs.getString(_prefKey);
      _loaded = true;
    }
    return (_apiKey == null || _apiKey!.trim().isEmpty) ? null : _apiKey!.trim();
  }

  Future<bool> get isConfigured async => (await getApiKey()) != null;

  /// Version synchrone (valable après un premier appel à [getApiKey]).
  bool get isConfiguredSync =>
      _loaded && _apiKey != null && _apiKey!.trim().isNotEmpty;

  /// Change quand la clé est ajoutée / modifiée (l'accueil se recharge).
  static final ValueNotifier<int> keyRevision = ValueNotifier(0);

  Future<void> setApiKey(String? key) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = key?.trim() ?? '';
    if (clean.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, clean);
    }
    _apiKey = clean;
    _loaded = true;
    keyRevision.value++;
    _loaded = true;
    _detailsCache.clear();
  }

  /// Vérifie qu'une clé fonctionne.
  Future<bool> testKey(String key) async {
    final res = await _get('/configuration', {}, overrideKey: key.trim());
    return res != null;
  }

  // ---- Cache disque des réponses TMDB ---------------------------------
  // Les listes (tendances, sagas, studios...) sont gardées sur le disque :
  // à la prochaine ouverture elles s'affichent tout de suite.

  Directory? _cacheDir;

  /// Une seule connexion réutilisée (au lieu d'en ouvrir une par requête).
  final http.Client _client = http.Client();
  final Map<String, (int, Map<String, dynamic>)> _memCache = {};

  Future<Directory?> _dir() async {
    if (_cacheDir != null) return _cacheDir;
    try {
      final base = await getApplicationSupportDirectory();
      final d = Directory('${base.path}${Platform.pathSeparator}tmdb_cache');
      if (!await d.exists()) await d.create(recursive: true);
      return _cacheDir = d;
    } catch (_) {
      return null;
    }
  }

  static String _hash(String s) {
    // Deux FNV-1a 32 bits : nom de fichier court et stable.
    var a = 0x811c9dc5, b = 0x01000193;
    for (final c in s.codeUnits) {
      a = ((a ^ c) * 0x01000193) & 0xFFFFFFFF;
      b = ((b ^ c) * 0x0100019d) & 0xFFFFFFFF;
    }
    return '${a.toRadixString(16)}${b.toRadixString(16)}${s.length}';
  }

  /// Durée de validité selon le type de données.
  static Duration _ttl(String path) {
    if (path.startsWith('/trending') ||
        path.startsWith('/discover') ||
        path.contains('popular') ||
        path.contains('top_rated') ||
        path.contains('upcoming') ||
        path.contains('on_the_air')) {
      return const Duration(hours: 12);
    }
    if (path.startsWith('/search') || path.startsWith('/collection') ||
        path.startsWith('/company') || path.startsWith('/network') ||
        path.contains('/images') || path.contains('external_ids') ||
        path.contains('credits')) {
      return const Duration(days: 30);
    }
    if (path.startsWith('/configuration')) return Duration.zero;
    return const Duration(days: 7); // fiches détaillées
  }

  Future<Map<String, dynamic>?> _get(
    String path,
    Map<String, String> params, {
    String? overrideKey,
  }) async {
    final key = overrideKey ?? await getApiKey();
    if (key == null || key.isEmpty) return null;

    final ttl = _ttl(path);
    final sortedParams = (params.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        .map((e) => '${e.key}=${e.value}')
        .join('&');
    final cacheKey = '$path?$sortedParams';
    final now = DateTime.now().millisecondsSinceEpoch;
    File? file;

    if (ttl > Duration.zero && overrideKey == null) {
      final mem = _memCache[cacheKey];
      if (mem != null && now - mem.$1 < ttl.inMilliseconds) return mem.$2;
      final dir = await _dir();
      if (dir != null) {
        file = File('${dir.path}${Platform.pathSeparator}${_hash(cacheKey)}.json');
        try {
          if (await file.exists()) {
            final stored = json.decode(await file.readAsString());
            if (stored is Map && stored['k'] == cacheKey && stored['d'] is Map<String, dynamic>) {
              final t = stored['t'] as int? ?? 0;
              final data = stored['d'] as Map<String, dynamic>;
              if (now - t < ttl.inMilliseconds) {
                _memCache[cacheKey] = (t, data);
                return data;
              }
            }
          }
        } catch (_) {}
      }
    }

    // Clé v3 (32 caractères) en paramètre, jeton v4 (long) en en-tête.
    final isBearer = key.length > 40;
    final query = <String, String>{
      ...params,
      if (!isBearer) 'api_key': key,
    };
    final uri = Uri.parse('$_base$path').replace(queryParameters: query);
    try {
      final res = await _client.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (isBearer) 'Authorization': 'Bearer $key',
        },
      ).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data is! Map<String, dynamic>) return null;
      if (file != null) {
        _memCache[cacheKey] = (now, data);
        try {
          await file.writeAsString(json.encode({'k': cacheKey, 't': now, 'd': data}));
        } catch (_) {}
      }
      return data;
    } catch (_) {
      // Hors ligne : on reprend l'ancienne version si elle existe.
      try {
        if (file != null && await file.exists()) {
          final stored = json.decode(await file.readAsString());
          if (stored is Map && stored['d'] is Map<String, dynamic>) {
            return stored['d'] as Map<String, dynamic>;
          }
        }
      } catch (_) {}
      return null;
    }
  }

  static String? _image(dynamic path, String size) {
    if (path is String && path.isNotEmpty) return '$_img/$size$path';
    return null;
  }

  /// Trouve la fiche d'un film. [tmdbId] (fourni par certains serveurs IPTV)
  /// est utilisé en priorité, sinon recherche par titre et année.
  Future<TmdbDetails?> getMovie({
    String? tmdbId,
    required String title,
    String? year,
  }) =>
      _getDetails(isTv: false, tmdbId: tmdbId, title: title, year: year);

  Future<TmdbDetails?> getTv({
    String? tmdbId,
    required String title,
    String? year,
  }) =>
      _getDetails(isTv: true, tmdbId: tmdbId, title: title, year: year);

  Future<TmdbDetails?> _getDetails({
    required bool isTv,
    String? tmdbId,
    required String title,
    String? year,
  }) async {
    final cacheKey = '${isTv ? 'tv' : 'movie'}|${tmdbId ?? ''}|$title|${year ?? ''}|$language';
    if (_detailsCache.containsKey(cacheKey)) return _detailsCache[cacheKey];
    if (!await isConfigured) return null;

    final type = isTv ? 'tv' : 'movie';
    Future<Map<String, dynamic>?> fetch(int id) => _get('/$type/$id', {
          'language': language,
          'append_to_response': 'credits,videos,external_ids',
          'include_video_language': '${language.split('-').first},en,null',
        });
    Future<int?> search() async {
      final found = await _searchId(isTv: isTv, title: title, year: year);
      // Sans résultat avec l'année, on réessaie sans.
      return found ?? (year != null ? await _searchId(isTv: isTv, title: title, year: null) : null);
    }

    // L'identifiant donné par le fournisseur est parfois faux ou manquant :
    // dans ce cas on cherche par le titre.
    int? id = int.tryParse(tmdbId ?? '');
    Map<String, dynamic>? data;
    if (id != null && id > 0) data = await fetch(id);
    if (data == null) {
      id = await search();
      if (id != null) data = await fetch(id);
    }
    if (id == null || data == null) {
      _detailsCache[cacheKey] = null;
      return null;
    }

    var overview = data['overview'] as String?;
    if (overview == null || overview.trim().isEmpty) {
      // Pas de résumé dans la langue choisie : on prend l'anglais.
      final en = await _get('/$type/$id', {'language': 'en-US'});
      overview = en?['overview'] as String?;
    }

    final credits = data['credits'] as Map<String, dynamic>? ?? {};
    final cast = (credits['cast'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .take(20)
        .map((c) => TmdbPerson(
              id: c['id'] as int,
              name: (c['name'] ?? '') as String,
              role: c['character'] as String?,
              photoUrl: _image(c['profile_path'], 'w185'),
            ))
        .toList();

    final directors = <String>[];
    if (isTv) {
      for (final c in (data['created_by'] as List? ?? [])) {
        if (c is Map && c['name'] is String) directors.add(c['name']);
      }
    } else {
      for (final c in (credits['crew'] as List? ?? [])) {
        if (c is Map && c['job'] == 'Director' && c['name'] is String) {
          directors.add(c['name']);
        }
      }
    }

    String? trailer;
    final videos = (data['videos']?['results'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .where((v) => v['site'] == 'YouTube')
        .toList();
    // Bande-annonce : VF d'abord, sinon VO (anglais), sinon n'importe laquelle.
    final lang = language.split('-').first;
    int score(Map<String, dynamic> v) {
      var sc = 0;
      if (v['iso_639_1'] == lang) sc += 100;
      if (v['iso_639_1'] == 'en') sc += 40;
      if (v['type'] == 'Trailer') sc += 20;
      if (v['type'] == 'Teaser') sc += 10;
      if (v['official'] == true) sc += 5;
      return sc;
    }
    videos.sort((a, b) => score(b).compareTo(score(a)));
    String? trailerLang;
    if (videos.isNotEmpty) {
      trailer = videos.first['key'] as String?;
      trailerLang = videos.first['iso_639_1'] as String?;
    }

    int? runtime = data['runtime'] as int?;
    if (runtime == null && isTv) {
      final rt = data['episode_run_time'];
      if (rt is List && rt.isNotEmpty && rt.first is int) runtime = rt.first;
    }

    final composers = <String>[];
    for (final c in (credits['crew'] as List? ?? [])) {
      if (c is Map &&
          (c['job'] == 'Original Music Composer' || c['job'] == 'Music') &&
          c['name'] is String &&
          !composers.contains(c['name'])) {
        composers.add(c['name']);
      }
    }
    final companies = <TmdbCompany>[];
    for (final c in (data[isTv ? 'networks' : 'production_companies'] as List? ?? [])) {
      if (c is Map && c['id'] is int && c['name'] is String) {
        companies.add(TmdbCompany(
          id: c['id'] as int,
          name: c['name'] as String,
          logoUrl: _image(c['logo_path'], 'w185'),
        ));
      }
    }
    final collection = data['belongs_to_collection'];
    final imdbId = (isTv
        ? (data['external_ids'] is Map ? data['external_ids']['imdb_id'] : null)
        : (data['imdb_id'] ??
            (data['external_ids'] is Map ? data['external_ids']['imdb_id'] : null))) as String?;

    final details = TmdbDetails(
      id: id,
      isTv: isTv,
      title: ((isTv ? data['name'] : data['title']) ?? title) as String,
      originalTitle:
          (isTv ? data['original_name'] : data['original_title']) as String?,
      overview: overview,
      voteAverage: (data['vote_average'] as num?)?.toDouble() ?? 0,
      voteCount: (data['vote_count'] as num?)?.toInt() ?? 0,
      releaseDate:
          (isTv ? data['first_air_date'] : data['release_date']) as String?,
      runtimeMinutes: runtime,
      genres: (data['genres'] as List? ?? [])
          .whereType<Map>()
          .map((g) => g['name'].toString())
          .toList(),
      posterUrl: _image(data['poster_path'], 'w500'),
      backdropUrl: _image(data['backdrop_path'], 'w1280'),
      cast: cast,
      directors: directors,
      trailerKey: trailer,
      trailerIsLocal: trailerLang == lang,
      composers: composers,
      companies: companies,
      collectionId: collection is Map ? collection['id'] as int? : null,
      collectionName: collection is Map ? collection['name'] as String? : null,
      imdbId: imdbId,
    );
    _detailsCache[cacheKey] = details;
    return details;
  }

  Future<int?> _searchId({
    required bool isTv,
    required String title,
    String? year,
  }) async {
    final data = await _get('/search/${isTv ? 'tv' : 'movie'}', {
      'query': title,
      'language': language,
      'include_adult': 'false',
      if (year != null) (isTv ? 'first_air_date_year' : 'year'): year,
    });
    final results = data?['results'] as List?;
    if (results == null || results.isEmpty) return null;
    final first = results.first;
    return first is Map ? first['id'] as int? : null;
  }

  /// Recherche d'acteurs / actrices par nom.
  Future<List<TmdbPerson>> searchPeople(String query) async {
    if (query.trim().isEmpty) return [];
    final data = await _get('/search/person', {
      'query': query.trim(),
      'language': language,
      'include_adult': 'false',
    });
    return (data?['results'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map((p) => TmdbPerson(
              id: p['id'] as int,
              name: (p['name'] ?? '') as String,
              photoUrl: _image(p['profile_path'], 'w185'),
              department: p['known_for_department'] as String?,
            ))
        .toList();
  }

  /// Filmographie complète (films + séries) d'une personne.
  Future<List<TmdbCredit>> getPersonCredits(int personId) async {
    final data = await _get('/person/$personId/combined_credits', {
      'language': language,
    });
    final list = <TmdbCredit>[];
    final seen = <String>{};
    final all = [
      ...(data?['cast'] as List? ?? []),
      ...(data?['crew'] as List? ?? []).where(
        (c) => c is Map && c['job'] == 'Director',
      ),
    ];
    for (final c in all.whereType<Map<String, dynamic>>()) {
      final isTv = c['media_type'] == 'tv';
      final id = c['id'] as int?;
      if (id == null || !seen.add('$isTv$id')) continue;
      final date = (isTv ? c['first_air_date'] : c['release_date']) as String?;
      list.add(TmdbCredit(
        id: id,
        isTv: isTv,
        title: ((isTv ? c['name'] : c['title']) ?? '') as String,
        originalTitle:
            (isTv ? c['original_name'] : c['original_title']) as String?,
        year: (date != null && date.length >= 4) ? date.substring(0, 4) : null,
        posterUrl: _image(c['poster_path'], 'w342'),
        character: c['character'] as String?,
        popularity: (c['popularity'] as num?)?.toDouble() ?? 0,
        originalLanguage: c['original_language'] as String?,
      ));
    }
    list.sort((a, b) => b.popularity.compareTo(a.popularity));
    return list;
  }

  // ------------------------------------------------------------------
  // Listes : tendances, classements, sagas, studios, prochaines sorties
  // ------------------------------------------------------------------

  final Map<String, (DateTime, List<TmdbItem>)> _listCache = {};

  TmdbItem? _itemFromJson(dynamic m, {bool? isTv}) {
    if (m is! Map) return null;
    final id = m['id'];
    if (id is! int) return null;
    final mediaType = m['media_type'];
    if (mediaType == 'person') return null;
    final tv = isTv ?? (mediaType == 'tv' || (m['name'] != null && m['title'] == null));
    final title = (tv ? m['name'] : m['title']) ?? m['title'] ?? m['name'];
    if (title is! String || title.isEmpty) return null;
    // Projets sans titre ("Untitled James Bond Film") : on les cache.
    if (title.toLowerCase().startsWith('untitled')) return null;
    return TmdbItem(
      id: id,
      isTv: tv,
      title: title,
      originalTitle: (tv ? m['original_name'] : m['original_title']) as String?,
      date: (tv ? m['first_air_date'] : m['release_date']) as String?,
      posterUrl: _image(m['poster_path'], 'w342'),
      backdropUrl: _image(m['backdrop_path'], 'w1280'),
      overview: m['overview'] as String?,
      vote: (m['vote_average'] as num?)?.toDouble() ?? 0,
      originalLanguage: m['original_language'] as String?,
    );
  }

  /// Récupère une liste paginée (mise en cache 6 h).
  Future<List<TmdbItem>> fetchList(
    String path, {
    Map<String, String> params = const {},
    int pages = 1,
    bool? isTv,
  }) async {
    final key = '$path|$params|$pages|$language';
    final cached = _listCache[key];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(hours: 6)) {
      return cached.$2;
    }
    if (!await isConfigured) return [];
    final out = <TmdbItem>[];
    final seen = <String>{};
    Future<Map<String, dynamic>?> pageData(int page) => _get(path, {
          'language': language,
          ...params,
          'page': '$page',
        });
    void add(Map<String, dynamic>? data) {
      final results = data?['results'] ?? data?['parts'];
      if (results is! List) return;
      for (final r in results) {
        final item = _itemFromJson(r, isTv: isTv);
        if (item != null && seen.add('${item.isTv}${item.id}')) out.add(item);
      }
    }

    // Page 1 d'abord (pour connaître le total), puis le reste en parallèle.
    final first = await pageData(1);
    add(first);
    final total = first?['total_pages'];
    final last = total is int ? (total < pages ? total : pages) : pages;
    if (first != null && last > 1) {
      final rest = await Future.wait([for (var p = 2; p <= last; p++) pageData(p)]);
      for (final d in rest) {
        add(d);
      }
    }
    _listCache[key] = (DateTime.now(), out);
    return out;
  }

  /// Cherche un film / une série par titre (premier résultat).
  Future<TmdbItem?> searchItem(String title, {required bool isTv, String? year}) async {
    Future<TmdbItem?> run(String? y) async {
      final data = await _get('/search/${isTv ? 'tv' : 'movie'}', {
        'query': title,
        'language': language,
        if (y != null) (isTv ? 'first_air_date_year' : 'year'): y,
      });
      final results = data?['results'];
      if (results is! List || results.isEmpty) return null;
      // Avec une année : le résultat sorti cette année-là (à un an près),
      // pas le plus populaire ("Elephant" 2003 ≠ "Elephant Man" 1980).
      final want = int.tryParse(year ?? '');
      if (want != null) {
        for (final r in results.take(10)) {
          if (r is! Map) continue;
          final d = '${r[isTv ? 'first_air_date' : 'release_date'] ?? ''}';
          final ry = d.length >= 4 ? int.tryParse(d.substring(0, 4)) : null;
          if (ry != null && (ry - want).abs() <= 1) return _itemFromJson(r, isTv: isTv);
        }
      }
      return _itemFromJson(results.first, isTv: isTv);
    }

    return await run(year) ?? (year != null ? await run(null) : null);
  }

  /// Tous les films d'une saga (collection TMDB), dans l'ordre de sortie.
  Future<List<TmdbItem>> collectionByName(String query) async {
    final key = 'collection|$query|$language';
    final cached = _listCache[key];
    if (cached != null) return cached.$2;
    final id = await _collectionId(query);
    if (id == null) return [];
    final list = await collectionParts(id);
    _listCache[key] = (DateTime.now(), list);
    return list;
  }

  final Map<int, String?> _collectionOverview = {};

  /// Trouve la bonne collection : le nom exact d'abord. Avant, on prenait
  /// le 1er résultat ("Alien Collection" donnait "Alien Sharks Collection",
  /// "Rocky Collection" donnait "Rocky Horror").
  Future<int?> _collectionId(String query) async {
    String norm(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'\b(the|collection|saga|la|le|les)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    final want = norm(query);
    Future<int?> pick(String lang) async {
      final search = await _get('/search/collection', {'query': query, 'language': lang});
      final results = search?['results'];
      if (results is! List || results.isEmpty) return null;
      int? exact, starts;
      for (final r in results) {
        if (r is! Map || r['id'] is! int) continue;
        final names = [r['name'], r['original_name']].whereType<String>().map(norm);
        if (names.any((n) => n == want)) {
          exact ??= r['id'] as int;
        } else if (starts == null &&
            names.any((n) => n.startsWith('$want ') && n.split(' ').length <= want.split(' ').length + 1)) {
          starts = r['id'] as int;
        }
      }
      return exact ?? starts ?? (results.first is Map ? results.first['id'] as int? : null);
    }
    return await pick('en-US') ?? await pick(language);
  }

  /// Noms de fichier de toutes les affiches (et images) d'un film/série.
  /// Sert à vérifier que la couverture du fournisseur est bien ce film.
  final Map<String, Future<Set<String>>> _posterFiles = {};
  Future<Set<String>> posterFiles(int id, {required bool isTv}) =>
      _posterFiles['${isTv ? 'tv' : 'movie'}$id'] ??= () async {
        // Sans filtre de langue (toutes les affiches), plus les principales
        // langues au cas où : une affiche russe ou hébraïque compte aussi.
        final results = await Future.wait([
          _get('/${isTv ? 'tv' : 'movie'}/$id/images', const {}),
          _get('/${isTv ? 'tv' : 'movie'}/$id/images', {
            'include_image_language': 'fr,en,null,ja,es,it,de,ar,ko,pt,ru,he,tr,pl,zh,hi,th,xx',
          }),
        ]);
        final out = <String>{};
        for (final data in results) {
          for (final k in ['posters', 'backdrops', 'logos']) {
            final l = data?[k];
            if (l is! List) continue;
            for (final img in l) {
              final f = img is Map ? img['file_path'] : null;
              if (f is String) out.add(f.replaceFirst('/', ''));
            }
          }
        }
        return out;
      }();

  /// Films / séries « dans le même style » (recommandations TMDB).
  Future<List<TmdbItem>> recommendations(int id, {required bool isTv}) async {
    final rec = await fetchList('/${isTv ? 'tv' : 'movie'}/$id/recommendations', pages: 2, isTv: isTv);
    if (rec.length >= 8) return rec;
    final sim = await fetchList('/${isTv ? 'tv' : 'movie'}/$id/similar', pages: 1, isTv: isTv);
    return [...rec, ...sim.where((t) => !rec.any((r) => r.id == t.id))];
  }

  /// Identifiant d'un mot-clé TMDB (ex. "batman", "spider-man").
  Future<int?> keywordId(String name) async {
    final data = await _get('/search/keyword', {'query': name});
    final results = data?['results'];
    if (results is! List) return null;
    for (final r in results) {
      if (r is Map && (r['name'] as String?)?.toLowerCase() == name.toLowerCase()) return r['id'] as int?;
    }
    return results.isNotEmpty && results.first is Map ? results.first['id'] as int? : null;
  }

  /// Résumé d'une saga (collection TMDB) par son nom.
  Future<String?> collectionOverview(String query) async {
    final id = await _collectionId(query);
    if (id == null) return null;
    if (!_collectionOverview.containsKey(id)) await collectionParts(id);
    final ov = _collectionOverview[id];
    if (ov != null) return ov;
    // Pas de résumé en français : on prend celui en anglais.
    final en = await _get('/collection/$id', {'language': 'en-US'});
    final o = en?['overview'];
    return (o is String && o.trim().isNotEmpty) ? o.trim() : null;
  }

  /// Distribution d'un film (ou distribution cumulée d'une série).
  /// Renvoie (id, nom, photo, rôle, ordre d'apparition au générique).
  Future<List<(int, String, String?, String?, int)>> castOf(int id, {required bool isTv}) async {
    final data = isTv
        ? await _get('/tv/$id/aggregate_credits', {'language': language})
        : await _get('/movie/$id/credits', {'language': language});
    final cast = data?['cast'];
    if (cast is! List) return const [];
    final out = <(int, String, String?, String?, int)>[];
    for (final c in cast.take(isTv ? 25 : 18)) {
      if (c is! Map) continue;
      final pid = c['id'];
      final name = c['name'];
      if (pid is! int || name is! String) continue;
      String? role = c['character'] as String?;
      final roles = c['roles'];
      if (role == null && roles is List && roles.isNotEmpty && roles.first is Map) {
        role = (roles.first as Map)['character'] as String?;
      }
      out.add((pid, name, _image(c['profile_path'], 'w185'), role, (c['order'] as int?) ?? 99));
    }
    return out;
  }

  Future<List<TmdbItem>> collectionParts(int collectionId) async {
    final data = await _get('/collection/$collectionId', {'language': language});
    final ov = data?['overview'];
    _collectionOverview[collectionId] = (ov is String && ov.trim().isNotEmpty) ? ov.trim() : null;
    final parts = data?['parts'];
    if (parts is! List) return [];
    final list = parts
        .map((p) => _itemFromJson(p, isTv: false))
        .whereType<TmdbItem>()
        .toList();
    list.sort((a, b) => (a.date ?? '9999').compareTo(b.date ?? '9999'));
    return list;
  }

  final Map<String, String?> _imdbIdCache = {};

  /// Identifiant IMDb d'un film / d'une série.
  Future<String?> imdbIdOf(int id, {required bool isTv}) async {
    final key = '${isTv ? 'tv' : 'movie'}:$id';
    if (_imdbIdCache.containsKey(key)) return _imdbIdCache[key];
    final data = await _get('/${isTv ? 'tv' : 'movie'}/$id/external_ids', {});
    final imdb = data?['imdb_id'] as String?;
    _imdbIdCache[key] = imdb;
    return imdb;
  }

  final Map<String, String?> _logoCache = {};

  /// Affiches des saisons d'une série : numéro de saison → image.
  Future<Map<int, String>> seasonPosters(int tvId) async {
    final data = await _get('/tv/$tvId', {'language': language});
    final out = <int, String>{};
    final seasons = data?['seasons'];
    if (seasons is List) {
      for (final s in seasons) {
        if (s is! Map) continue;
        final n = s['season_number'];
        final img = _image(s['poster_path'], 'w342');
        if (n is int && img != null) out[n] = img;
      }
    }
    return out;
  }

  /// Identifiant TVDB d'une série (pour Fanart.tv).
  Future<int?> tvdbIdOf(int id) async {
    final data = await _get('/tv/$id/external_ids', {});
    final v = data?['tvdb_id'];
    return v is int ? v : null;
  }

  /// Fond d'écran : Fanart.tv (haute qualité) si possible, sinon TMDB.
  Future<String?> bestBackdrop(int id, {required bool isTv, String? fallback}) async {
    if (await FanartService.instance.getApiKey() != null) {
      final tvdb = isTv ? await tvdbIdOf(id) : null;
      final fan = isTv
          ? (tvdb == null ? null : await FanartService.instance.showBackground(tvdb))
          : await FanartService.instance.movieBackground(id);
      if (fan != null) return fan;
    }
    return fallback;
  }

  /// Fiche courte d'un film / d'une série par identifiant (+ durée en minutes).
  Future<(TmdbItem, int?)?> itemById(int id, {required bool isTv}) async {
    final data = await _get('/${isTv ? 'tv' : 'movie'}/$id', {'language': language});
    if (data == null) return null;
    final item = _itemFromJson(data, isTv: isTv);
    if (item == null) return null;
    final rt = data['runtime'];
    return (item, rt is int ? rt : null);
  }

  /// Logo du titre (PNG transparent) : français, sinon anglais, sinon autre.
  Future<String?> titleLogo(int id, {required bool isTv}) async {
    final key = '${isTv ? 'tv' : 'movie'}:$id';
    if (_logoCache.containsKey(key)) return _logoCache[key];
    // Fanart.tv d'abord (logos plus nets), si la clé est enregistrée.
    if (await FanartService.instance.getApiKey() != null) {
      final tvdb = isTv ? await tvdbIdOf(id) : null;
      final fan = isTv
          ? (tvdb == null ? null : await FanartService.instance.showLogo(tvdb))
          : await FanartService.instance.movieLogo(id);
      if (fan != null) return _logoCache[key] = fan;
    }
    final lang = language.split('-').first;
    final data = await _get('/${isTv ? 'tv' : 'movie'}/$id/images', {
      'include_image_language': '$lang,en,null',
    });
    String? url;
    final logos = (data?['logos'] as List? ?? []).whereType<Map>().toList();
    if (logos.isNotEmpty) {
      int score(Map l) =>
          (l['iso_639_1'] == lang ? 100 : l['iso_639_1'] == 'en' ? 50 : 0) +
          (((l['vote_average'] as num?) ?? 0) * 2).round();
      logos.sort((a, b) => score(b).compareTo(score(a)));
      final path = logos.first['file_path'] as String?;
      if (path != null && !path.endsWith('.svg')) url = '$_img/w500$path';
    }
    _logoCache[key] = url;
    return url;
  }

  /// Image de fond d'une collection (saga).
  Future<({String? backdrop, int? firstId})> collectionArt(String query) async {
    final search = await _get('/search/collection', {'query': query});
    final results = search?['results'];
    if (results is! List || results.isEmpty || results.first is! Map) {
      return (backdrop: null, firstId: null);
    }
    final first = results.first as Map;
    final parts = first['id'] is int ? await collectionParts(first['id'] as int) : <TmdbItem>[];
    // Le film le plus récent déjà sorti, avec une image, sert de vitrine.
    final today = DateTime.now().toIso8601String().substring(0, 10);
    TmdbItem? showcase;
    for (final p in parts.reversed) {
      if (p.backdropUrl != null && (p.date ?? '').compareTo(today) <= 0) {
        showcase = p;
        break;
      }
    }
    showcase ??= parts.isNotEmpty ? parts.first : null;
    return (
      backdrop: _image(first['backdrop_path'], 'w1280') ?? showcase?.backdropUrl,
      firstId: showcase?.id,
    );
  }

  final Map<String, TmdbCompany?> _companyCache = {};

  /// Studio par son nom (ex. "Studio Ghibli").
  Future<TmdbCompany?> searchCompany(String name) async {
    if (_companyCache.containsKey(name)) return _companyCache[name];
    final data = await _get('/search/company', {'query': name});
    final results = data?['results'];
    TmdbCompany? company;
    if (results is List && results.isNotEmpty) {
      // Le nom exact d'abord, sinon celui qui a un logo.
      Map? best;
      for (final r in results) {
        if (r is Map && (r['name'] as String?)?.toLowerCase() == name.toLowerCase()) {
          best ??= r;
          if (r['logo_path'] != null) {
            best = r;
            break;
          }
        }
      }
      best ??= results.first is Map ? results.first as Map : null;
      if (best != null && best['id'] is int) {
        company = TmdbCompany(
          id: best['id'] as int,
          name: (best['name'] ?? name) as String,
          logoUrl: _image(best['logo_path'], 'w300'),
        );
      }
    }
    _companyCache[name] = company;
    return company;
  }

  /// Chaîne / plateforme (Netflix, HBO...) par son identifiant.
  Future<TmdbCompany?> getNetwork(int id) async {
    final key = 'network:$id';
    if (_companyCache.containsKey(key)) return _companyCache[key];
    final data = await _get('/network/$id', {});
    final c = data == null
        ? null
        : TmdbCompany(
            id: id,
            name: (data['name'] ?? '') as String,
            logoUrl: _image(data['logo_path'], 'w300'),
          );
    _companyCache[key] = c;
    return c;
  }

  /// Personne (réalisateur...) par son nom.
  Future<TmdbPerson?> findPerson(String name) async {
    final people = await searchPeople(name);
    return people.isEmpty ? null : people.first;
  }

  /// Âge conseillé (0 = tous publics) et genre horreur, pour le mode enfants.
  /// Renvoie null si l'œuvre n'est pas trouvée ou sans clé TMDB.
  Future<({int? age, bool horror})?> getAgeInfo({
    required bool isTv,
    String? tmdbId,
    required String title,
    String? year,
  }) async {
    if (!await isConfigured) return null;
    int? id = int.tryParse(tmdbId ?? '');
    if (id == null || id <= 0) {
      id = await _searchId(isTv: isTv, title: title, year: year);
      if (id == null && year != null) {
        id = await _searchId(isTv: isTv, title: title, year: null);
      }
    }
    if (id == null) return null;

    final data = await _get('/${isTv ? 'tv' : 'movie'}/$id', {
      'append_to_response': isTv ? 'content_ratings' : 'release_dates',
    });
    if (data == null) return null;

    final genreIds = (data['genres'] as List? ?? [])
        .whereType<Map>()
        .map((g) => g['id'])
        .toSet();
    // 27 = Horreur (films). Pour les séries : Mystère/Thriller n'est pas bloqué.
    final horror = genreIds.contains(27);

    final byCountry = <String, List<String>>{};
    if (isTv) {
      for (final r in (data['content_ratings']?['results'] as List? ?? [])) {
        if (r is Map && r['rating'] is String) {
          byCountry.putIfAbsent(r['iso_3166_1'] as String, () => []).add(r['rating']);
        }
      }
    } else {
      for (final r in (data['release_dates']?['results'] as List? ?? [])) {
        if (r is! Map) continue;
        for (final d in (r['release_dates'] as List? ?? [])) {
          if (d is Map && d['certification'] is String && (d['certification'] as String).isNotEmpty) {
            byCountry.putIfAbsent(r['iso_3166_1'] as String, () => []).add(d['certification']);
          }
        }
      }
    }

    int? age;
    for (final c in ['FR', 'BE', 'CH', 'CA', 'US', 'GB', 'DE']) {
      final list = byCountry[c];
      if (list == null) continue;
      for (final cert in list) {
        final a = _certToAge(cert);
        if (a != null && (age == null || a > age)) age = a;
      }
      if (age != null) break;
    }
    if (data['adult'] == true) age = 18;
    return (age: age, horror: horror);
  }

  static int? _certToAge(String cert) {
    final c = cert.trim().toUpperCase();
    const map = {
      'U': 0, 'TP': 0, 'TOUS PUBLICS': 0, 'G': 0, 'TV-Y': 0, 'TV-G': 0,
      'TV-Y7': 7, 'PG': 7, 'TV-PG': 10, 'PG-13': 12, 'TV-14': 14,
      'R': 16, 'TV-MA': 17, 'NC-17': 18, 'X': 18, 'A': 0, '12A': 12,
      'FSK 0': 0, 'FSK 6': 6, 'FSK 12': 12, 'FSK 16': 16, 'FSK 18': 18,
    };
    if (map.containsKey(c)) return map[c];
    final digits = RegExp(r'(\d{1,2})').firstMatch(c);
    return digits != null ? int.parse(digits.group(1)!) : null;
  }
}
