import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/models/series.dart';
import 'package:another_iptv_player/models/vod_streams.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/get_playlist_type.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:flutter/foundation.dart';

class _Entry<T> {
  final T item;
  final String? year;
  final String key;
  _Entry(this.item, this.year, this.key);

  List<String>? _tokens;
  List<String> get tokens => _tokens ??= CatalogIndex.tokensOf(key);
}

/// Index en mémoire de tout le catalogue films / séries de la playlist
/// courante, par titre normalisé. Sert à retrouver toutes les versions d'un
/// film, les favoris d'un ancien abonnement et les films d'un acteur.
class CatalogIndex {
  CatalogIndex._();

  static String? _playlistId;
  static Map<String, List<_Entry<VodStream>>> _movies = {};
  static Map<String, List<_Entry<SeriesStream>>> _series = {};
  static Map<int, List<_Entry<VodStream>>> _moviesByYear = {};

  // ---- Comparaison souple des titres -------------------------------
  // "Transformers 2 : La Revanche" ≈ "Transformers : La Revanche",
  // "Da Vinci Code" ≈ "The Da Vinci Code", "Rocky II" ≈ "Rocky 2".
  static const _stopWords = {
    'le', 'la', 'les', 'l', 'un', 'une', 'des', 'de', 'du', 'd', 'et',
    'the', 'a', 'an', 'of', 'and', 'au', 'aux', 'en',
  };
  static const _roman = {'ii': '2', 'iii': '3', 'iv': '4', 'vi': '6', 'vii': '7', 'viii': '8'};

  static List<String> tokensOf(String key) => key
      .split(' ')
      .where((t) => t.isNotEmpty && !_stopWords.contains(t))
      .map((t) => _roman[t] ?? t)
      .toList();

  /// Ressemblance 0..1 entre deux titres (le premier mot doit être le même).
  static double similarity(List<String> a, List<String> b) {
    if (a.isEmpty || b.isEmpty || a.first != b.first) return 0;
    final sa = a.toSet();
    final sb = b.toSet();
    final inter = sa.intersection(sb).length;
    return inter / sa.union(sb).length;
  }
  static Future<void>? _loading;

  static void invalidate() {
    _playlistId = null;
    _movies = {};
    _series = {};
    _moviesByYear = {};
    _loading = null;
  }

  static Future<void> ensureLoaded() {
    final playlist = AppState.currentPlaylist;
    if (playlist == null || !isXtreamCode) return Future.value();
    if (_playlistId == playlist.id && _loading != null) return _loading!;
    _playlistId = playlist.id;
    _loading = _load(playlist.id);
    return _loading!;
  }

  static Future<void> _load(String playlistId) async {
    try {
      final db = getIt<AppDatabase>();
      final movies = await db.getVodStreamsByPlaylistId(playlistId);
      final series = await db.getSeriesStreamsByPlaylistId(playlistId);

      // L'analyse des titres se fait hors du thread de l'interface.
      final movieKeys = await compute(_parseAll, movies.map((m) => m.name).toList());
      final seriesKeys = await compute(_parseAll, series.map((s) => s.name).toList());

      final movieMap = <String, List<_Entry<VodStream>>>{};
      for (var i = 0; i < movies.length; i++) {
        final k = movieKeys[i];
        movieMap.putIfAbsent(k[0], () => []).add(_Entry(movies[i], k[1].isEmpty ? null : k[1], k[0]));
      }
      final seriesMap = <String, List<_Entry<SeriesStream>>>{};
      for (var i = 0; i < series.length; i++) {
        final k = seriesKeys[i];
        seriesMap.putIfAbsent(k[0], () => []).add(_Entry(series[i], k[1].isEmpty ? null : k[1], k[0]));
      }

      if (_playlistId == playlistId) {
        _movies = movieMap;
        _series = seriesMap;
        _moviesByYear = {};
        for (final list in movieMap.values) {
          for (final e in list) {
            final y = int.tryParse(e.year ?? '');
            if (y != null) _moviesByYear.putIfAbsent(y, () => []).add(e);
          }
        }
      }
    } catch (e) {
      debugPrint('CatalogIndex load error: $e');
    }
  }

  static List<List<String>> _parseAll(List<String> names) {
    return names.map((n) {
      final p = TitleNormalizer.parse(n);
      return [p.key, p.year ?? ''];
    }).toList();
  }

  static bool _yearMatches(String? a, String? b) {
    if (a == null || b == null) return true;
    final ya = int.tryParse(a);
    final yb = int.tryParse(b);
    if (ya == null || yb == null) return a == b;
    return (ya - yb).abs() <= 1; // tolère un an d'écart (sortie FR / US)
  }

  static ContentItem movieToItem(VodStream x) => ContentItem(
        x.streamId,
        x.name,
        x.streamIcon,
        ContentType.vod,
        containerExtension: x.containerExtension,
        vodStream: x,
      );

  static ContentItem seriesToItem(SeriesStream x) => ContentItem(
        x.seriesId,
        x.name,
        x.cover ?? '',
        ContentType.series,
        seriesStream: x,
      );

  /// Toutes les versions disponibles d'un film (meilleure qualité d'abord).
  static Future<List<ContentItem>> movieVersions(String rawName) async {
    await ensureLoaded();
    final p = TitleNormalizer.parse(rawName);
    final entries = _movies[p.key] ?? const [];
    final items = entries
        .where((e) => _yearMatches(p.year, e.year))
        .map((e) => movieToItem(e.item))
        .toList();
    return ContentGrouping.sortVersions(items);
  }

  /// Toutes les versions d'une série (FHD, SD, MULTI...).
  static Future<List<ContentItem>> seriesVersions(String rawName) async {
    await ensureLoaded();
    final p = TitleNormalizer.parse(rawName);
    final entries = _series[p.key] ?? const <_Entry<SeriesStream>>[];
    final items = entries
        .where((e) => _yearMatches(p.year, e.year))
        .map((e) => seriesToItem(e.item))
        .toList();
    return ContentGrouping.sortVersions(items);
  }

  /// Cherche un film par titre (et titre original) + année facultative.
  static Future<List<ContentItem>> findMovies(
    List<String> titles, {
    String? year,
    String? originalLanguage,
  }) async {
    final c = await movieCandidates(
      titles,
      year: year,
      originalLanguage: originalLanguage,
    );
    return c.map((e) => e.$1).toList();
  }

  /// Candidats pour un film, avec l'année trouvée dans leur nom (ou null).
  static Future<List<(ContentItem, String?)>> movieCandidates(
    List<String> titles, {
    String? year,
    String? originalLanguage,
  }) async {
    await ensureLoaded();
    final seen = <String>{};
    final out = <(ContentItem, String?)>[];
    void add(_Entry<VodStream> e) {
      if (seen.add(e.item.streamId)) out.add((movieToItem(e.item), e.year));
    }

    // 1. Même titre, même année (à un an près).
    for (final t in titles) {
      final key = TitleNormalizer.normalizeKey(t);
      for (final e in _movies[key] ?? const <_Entry<VodStream>>[]) {
        if (_yearMatches(year, e.year)) add(e);
      }
    }
    final y = int.tryParse(year ?? '');
    if (out.isNotEmpty || y == null) return out;

    // 2. Même titre, sortie française plus tardive (films étrangers :
    //    Ghibli, films coréens...). Pas pour les films américains (remakes).
    if (originalLanguage != null && originalLanguage != 'en') {
      for (final t in titles) {
        final key = TitleNormalizer.normalizeKey(t);
        for (final e in _movies[key] ?? const <_Entry<VodStream>>[]) {
          final ey = int.tryParse(e.year ?? '');
          if (ey != null && ey - y > 1 && ey - y <= 12) add(e);
        }
      }
      if (out.isNotEmpty) return out;
    }

    // 3. Titre proche, même année (sous-titre, numéro, article différents).
    final targets = titles.map((t) => tokensOf(TitleNormalizer.normalizeKey(t))).toList();
    var bestScore = 0.0;
    String? bestKey;
    for (var yy = y - 1; yy <= y + 1; yy++) {
      for (final e in _moviesByYear[yy] ?? const <_Entry<VodStream>>[]) {
        for (final tk in targets) {
          final sc = similarity(tk, e.tokens);
          if (sc > bestScore) {
            bestScore = sc;
            bestKey = e.key;
          }
        }
      }
    }
    if (bestKey != null && bestScore >= 0.6) {
      for (final e in _movies[bestKey] ?? const <_Entry<VodStream>>[]) {
        final ey = int.tryParse(e.year ?? '');
        if (ey != null && (ey - y).abs() <= 1) add(e);
      }
    }
    return out;
  }

  /// Cherche une série par titre (et titre original).
  static Future<List<ContentItem>> findSeries(List<String> titles) async {
    await ensureLoaded();
    final seen = <String>{};
    final out = <ContentItem>[];
    for (final t in titles) {
      final key = TitleNormalizer.normalizeKey(t);
      for (final e in _series[key] ?? const <_Entry<SeriesStream>>[]) {
        if (seen.add(e.item.seriesId)) out.add(seriesToItem(e.item));
      }
    }
    if (out.isNotEmpty) return out;

    // Titre proche (au moins 2 mots significatifs, très ressemblant).
    final targets = titles
        .map((t) => tokensOf(TitleNormalizer.normalizeKey(t)))
        .where((t) => t.length >= 2)
        .toList();
    if (targets.isEmpty) return out;
    var bestScore = 0.0;
    String? bestKey;
    for (final list in _series.values) {
      final e = list.first;
      for (final tk in targets) {
        final sc = similarity(tk, e.tokens);
        if (sc > bestScore) {
          bestScore = sc;
          bestKey = e.key;
        }
      }
    }
    if (bestKey != null && bestScore >= 0.75) {
      for (final e in _series[bestKey]!) {
        if (seen.add(e.item.seriesId)) out.add(seriesToItem(e.item));
      }
    }
    return out;
  }

  /// Retrouve un élément du catalogue courant à partir de son nom
  /// (utilisé pour les favoris enregistrés avec un autre abonnement).
  static Future<ContentItem?> findByName(
    String rawName,
    ContentType type,
  ) async {
    await ensureLoaded();
    final p = TitleNormalizer.parse(rawName);
    if (type == ContentType.vod) {
      final versions = await movieVersions(rawName);
      if (versions.isEmpty) return null;
      final main = versions.first;
      main.variants = versions;
      return main;
    }
    if (type == ContentType.series) {
      final entries = _series[p.key] ?? const <_Entry<SeriesStream>>[];
      for (final e in entries) {
        if (_yearMatches(p.year, e.year)) return seriesToItem(e.item);
      }
    }
    return null;
  }
}
