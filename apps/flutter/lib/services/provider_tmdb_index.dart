import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Identifiant TMDB donné par le fournisseur lui-même pour chaque film /
/// série (champ « tmdb » de sa liste, ou fiche détaillée).
///
/// C'est la solution « une fois pour toutes » : quand on le connaît, on ne
/// devine plus d'après le nom. Le bon film est trouvé à coup sûr (plus de
/// « pas encore disponible » à tort) et un autre film ne peut plus être pris
/// à sa place (plus de fausse couverture).
class ProviderTmdbIndex {
  ProviderTmdbIndex._();

  static String? _playlistId;
  static final Map<String, int> _movie = {}; // streamId → tmdb
  static final Map<String, int> _series = {}; // seriesId → tmdb
  static final Map<int, List<String>> _movieRev = {};
  static final Map<int, List<String>> _seriesRev = {};
  static Future<void>? _loading;

  static Future<File> _file(String playlistId) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}provider_tmdb_$playlistId.json');
  }

  static int? _int(dynamic v) {
    if (v is int) return v > 0 ? v : null;
    final i = int.tryParse('${v ?? ''}'.trim());
    return (i != null && i > 0) ? i : null;
  }

  static void _put(Map<String, int> map, Map<int, List<String>> rev, String id, int tmdb) {
    final old = map[id];
    if (old == tmdb) return;
    if (old != null) rev[old]?.remove(id);
    map[id] = tmdb;
    rev.putIfAbsent(tmdb, () => []).add(id);
  }

  static Future<void> ensureLoaded(String playlistId) {
    if (_playlistId == playlistId && _loading != null) return _loading!;
    _playlistId = playlistId;
    _movie.clear();
    _series.clear();
    _movieRev.clear();
    _seriesRev.clear();
    return _loading = () async {
      try {
        final f = await _file(playlistId);
        if (!await f.exists()) return;
        final data = json.decode(await f.readAsString()) as Map<String, dynamic>;
        (data['movies'] as Map? ?? {}).forEach((k, v) {
          final t = _int(v);
          if (t != null) _put(_movie, _movieRev, '$k', t);
        });
        (data['series'] as Map? ?? {}).forEach((k, v) {
          final t = _int(v);
          if (t != null) _put(_series, _seriesRev, '$k', t);
        });
      } catch (_) {}
    }();
  }

  static Future<void> _save() async {
    final id = _playlistId;
    if (id == null) return;
    try {
      final f = await _file(id);
      await f.writeAsString(json.encode({'movies': _movie, 'series': _series}));
    } catch (_) {}
  }

  /// Au téléchargement de la liste du fournisseur (Actualiser).
  static Future<int> ingest(String playlistId, List<dynamic> rawList, {required bool isTv}) async {
    await ensureLoaded(playlistId);
    var n = 0;
    for (final j in rawList) {
      if (j is! Map) continue;
      final id = '${j[isTv ? 'series_id' : 'stream_id'] ?? ''}';
      final tmdb = _int(j['tmdb'] ?? j['tmdb_id']);
      if (id.isEmpty || tmdb == null) continue;
      _put(isTv ? _series : _movie, isTv ? _seriesRev : _movieRev, id, tmdb);
      n++;
    }
    await _save();
    return n;
  }

  /// Appris en ouvrant la fiche détaillée d'un film (get_vod_info).
  static Future<void> learn(String id, int tmdb, {required bool isTv}) async {
    if (_playlistId == null) return;
    _put(isTv ? _series : _movie, isTv ? _seriesRev : _movieRev, id, tmdb);
    await _save();
  }

  /// Identifiant TMDB connu d'un film / d'une série du fournisseur.
  static int? tmdbOf(String id, {required bool isTv}) => (isTv ? _series : _movie)[id];

  /// Films / séries du fournisseur qui correspondent à cet identifiant TMDB.
  static List<String> itemsFor(int tmdb, {required bool isTv}) =>
      List.unmodifiable((isTv ? _seriesRev : _movieRev)[tmdb] ?? const <String>[]);

  static int get knownMovies => _movie.length;
  static int get knownSeries => _series.length;
}
