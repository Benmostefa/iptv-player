import 'dart:async';
import 'dart:convert';

import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/models/watch_history.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Code à saisir sur trakt.tv/activate pour connecter l'appli.
class TraktDeviceCode {
  final String deviceCode;
  final String userCode;
  final String url;
  final int interval;
  final int expiresIn;
  const TraktDeviceCode(this.deviceCode, this.userCode, this.url, this.interval, this.expiresIn);
}

/// Élément renvoyé par Trakt (identifiant TMDB + progression éventuelle).
class TraktEntry {
  final int tmdbId;
  final bool isTv;
  final double? progress; // 0..100
  final DateTime? pausedAt;
  const TraktEntry(this.tmdbId, this.isTv, {this.progress, this.pausedAt});
}

/// Trakt.tv : synchronise ce que tu regardes entre tes appareils,
/// ta liste « À voir » et des recommandations personnelles.
///
/// Il faut créer une « application » (gratuite) sur
/// https://trakt.tv/oauth/applications/new pour obtenir Client ID et Secret.
class TraktService {
  TraktService._();

  static const _base = 'https://api.trakt.tv';

  /// Connexion (codes, jetons) : nouveau serveur d'authentification Trakt.
  static const _auth = 'https://auth.trakt.tv';
  static const _kClientId = 'trakt_client_id';
  static const _kClientSecret = 'trakt_client_secret';
  static const _kAccess = 'trakt_access_token';
  static const _kRefresh = 'trakt_refresh_token';
  static const _kExpires = 'trakt_expires_at';
  static const _kUser = 'trakt_user';
  static const _kTmdbOf = 'trakt_tmdb_of_v1';

  static final http.Client _client = http.Client();

  /// Change quand on se connecte / déconnecte (l'accueil se met à jour).
  static final ValueNotifier<int> revision = ValueNotifier(0);

  /// Pendant l'import depuis Trakt, on ne renvoie pas les positions à Trakt.
  static bool suppressPush = false;

  static Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  static Future<(String?, String?)> credentials() async {
    final p = await _prefs;
    return (p.getString(_kClientId), p.getString(_kClientSecret));
  }

  static Future<void> setCredentials(String id, String secret) async {
    final p = await _prefs;
    await p.setString(_kClientId, id.trim());
    if (secret.trim().isEmpty) {
      await p.remove(_kClientSecret);
    } else {
      await p.setString(_kClientSecret, secret.trim());
    }
  }

  static Future<bool> get isConnected async => (await _prefs).getString(_kAccess) != null;

  static Future<String?> get userName async => (await _prefs).getString(_kUser);

  static Future<void> disconnect() async {
    final p = await _prefs;
    for (final k in [_kAccess, _kRefresh, _kExpires, _kUser]) {
      await p.remove(k);
    }
    revision.value++;
  }

  // ---- Connexion (code à saisir sur trakt.tv/activate) ------------------

  static Future<TraktDeviceCode?> startDeviceLogin() async {
    final (id, _) = await credentials();
    if (id == null || id.isEmpty) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$_auth/oauth/device/code'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'client_id': id}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final d = json.decode(res.body) as Map<String, dynamic>;
      return TraktDeviceCode(
        d['device_code'] as String,
        d['user_code'] as String,
        d['verification_url'] as String? ?? 'https://trakt.tv/activate',
        (d['interval'] as num?)?.toInt() ?? 5,
        (d['expires_in'] as num?)?.toInt() ?? 600,
      );
    } catch (_) {
      return null;
    }
  }

  /// Attend que l'utilisateur ait saisi le code. true = connecté.
  static Future<bool> waitForLogin(TraktDeviceCode code, {bool Function()? cancelled}) async {
    final (id, secret) = await credentials();
    if (id == null || id.isEmpty) return false;
    final end = DateTime.now().add(Duration(seconds: code.expiresIn));
    var interval = code.interval;
    while (DateTime.now().isBefore(end)) {
      await Future.delayed(Duration(seconds: interval));
      if (cancelled?.call() ?? false) return false;
      try {
        final res = await _client
            .post(
              Uri.parse('$_auth/oauth/device/token'),
              headers: {'Content-Type': 'application/json'},
              body: json.encode({
                'code': code.deviceCode,
                'client_id': id,
                // Les nouvelles applis Trakt n'ont plus de « secret ».
                if (secret != null && secret.isNotEmpty) 'client_secret': secret,
              }),
            )
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          await _saveTokens(json.decode(res.body) as Map<String, dynamic>);
          await _loadUser();
          revision.value++;
          return true;
        }
        if (res.statusCode == 429) interval += 1; // trop rapide
        if (res.statusCode == 404 || res.statusCode == 409 || res.statusCode == 410 || res.statusCode == 418) {
          return false; // code invalide, déjà utilisé, expiré ou refusé
        }
      } catch (_) {}
    }
    return false;
  }

  static Future<void> _saveTokens(Map<String, dynamic> d) async {
    final p = await _prefs;
    await p.setString(_kAccess, d['access_token'] as String);
    if (d['refresh_token'] is String) await p.setString(_kRefresh, d['refresh_token'] as String);
    final created = (d['created_at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final expires = (d['expires_in'] as num?)?.toInt() ?? 604800; // 7 jours
    await p.setInt(_kExpires, created + expires);
  }

  static Future<void> _loadUser() async {
    final d = await _api('GET', '/users/settings');
    final user = d is Map ? d['user'] : null;
    final name = user is Map ? user['username'] : null;
    if (name is String) await (await _prefs).setString(_kUser, name);
  }

  static Future<String?> _token() async {
    final p = await _prefs;
    final access = p.getString(_kAccess);
    if (access == null) return null;
    final exp = p.getInt(_kExpires) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch ~/ 1000 < exp - 3600) return access;
    // Jeton bientôt expiré : on le renouvelle.
    final (id, secret) = await credentials();
    final refresh = p.getString(_kRefresh);
    if (id == null || refresh == null) return access;
    try {
      final res = await _client.post(
        Uri.parse('$_auth/oauth/token'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'refresh_token': refresh,
          'client_id': id,
          if (secret != null && secret.isNotEmpty) 'client_secret': secret,
          'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob',
          'grant_type': 'refresh_token',
        }),
      );
      if (res.statusCode == 200) {
        await _saveTokens(json.decode(res.body) as Map<String, dynamic>);
        return p.getString(_kAccess);
      }
    } catch (_) {}
    return access;
  }

  static Future<dynamic> _api(String method, String path, {Object? body}) async {
    final (id, _) = await credentials();
    final token = await _token();
    if (id == null || token == null) return null;
    final headers = {
      'Content-Type': 'application/json',
      'trakt-api-version': '2',
      'trakt-api-key': id,
      'Authorization': 'Bearer $token',
    };
    try {
      final uri = Uri.parse('$_base$path');
      final res = await (method == 'POST'
              ? _client.post(uri, headers: headers, body: json.encode(body ?? {}))
              : method == 'DELETE'
                  ? _client.delete(uri, headers: headers)
                  : _client.get(uri, headers: headers))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 401) {
        await disconnect(); // connexion révoquée
        return null;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      if (res.body.isEmpty) return const <String, dynamic>{}; // succès sans contenu
      return json.decode(utf8.decode(res.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  // ---- Lecture : envoi de la progression ---------------------------------

  static final Map<String, Timer> _pending = {};
  static final Map<String, double> _lastSent = {};

  /// Appelé à chaque enregistrement de la position de lecture (film).
  static void onProgress(WatchHistory h) {
    if (suppressPush) return;
    if (h.contentType != ContentType.vod && h.contentType != ContentType.series) return;
    final total = h.totalDuration?.inMilliseconds ?? 0;
    final done = h.watchDuration?.inMilliseconds ?? 0;
    if (total < 120000 || done <= 0) return;
    final progress = (done / total * 100).clamp(0.0, 100.0);
    final last = _lastSent[h.streamId];
    if (last != null && (progress - last).abs() < 2 && progress < 90) return;
    _pending[h.streamId]?.cancel();
    _pending[h.streamId] = Timer(const Duration(seconds: 15), () async {
      _pending.remove(h.streamId);
      if (!await isConnected) return;
      Map<String, dynamic>? target;
      if (h.contentType == ContentType.vod) {
        final tmdb = await _tmdbIdFor(h);
        if (tmdb != null) {
          target = {
            'movie': {
              'ids': {'tmdb': tmdb},
            },
          };
        }
      } else {
        target = await _episodeTarget(h);
      }
      if (target == null) return;
      final ok = await _api(
        'POST',
        progress >= 90 ? '/scrobble/stop' : '/scrobble/pause',
        body: {
          ...target,
          'progress': double.parse(progress.toStringAsFixed(1)),
        },
      );
      if (ok != null) _lastSent[h.streamId] = progress;
    });
  }

  /// Identifiant TMDB d'un film de l'abonnement (gardé en mémoire).
  static Future<int?> _tmdbIdFor(WatchHistory h) async {
    final p = await _prefs;
    final map = Map<String, dynamic>.from(json.decode(p.getString(_kTmdbOf) ?? '{}') as Map);
    final known = map[h.streamId];
    if (known is int) return known;
    final parsed = TitleNormalizer.parse(h.title);
    final t = await TmdbService.instance.searchItem(parsed.title, isTv: false, year: parsed.year);
    if (t == null) return null;
    map[h.streamId] = t.id;
    await p.setString(_kTmdbOf, json.encode(map));
    return t.id;
  }

  /// Épisode de série : identifiant TMDB de la série + saison + numéro.
  static Future<Map<String, dynamic>?> _episodeTarget(WatchHistory h) async {
    final db = getIt<AppDatabase>();
    final ep = await db.findEpisodesById(h.streamId, h.playlistId);
    if (ep == null) return null;
    final show = await showTmdbId(h.playlistId, ep.seriesId);
    if (show == null) return null;
    return {
      'show': {
        'ids': {'tmdb': show},
      },
      'episode': {'season': ep.season, 'number': ep.episodeNum},
    };
  }

  /// Identifiant TMDB d'une série de l'abonnement (gardé en mémoire).
  static Future<int?> showTmdbId(String playlistId, String seriesId) async {
    final p = await _prefs;
    final map = Map<String, dynamic>.from(json.decode(p.getString(_kTmdbOf) ?? '{}') as Map);
    final known = map['tv:$seriesId'];
    if (known is int) return known;
    final db = getIt<AppDatabase>();
    final row = await (db.select(db.seriesStreams)
          ..where((t) => t.playlistId.equals(playlistId))
          ..where((t) => t.seriesId.equals(seriesId)))
        .getSingleOrNull();
    if (row == null) return null;
    final parsed = TitleNormalizer.parse(row.name);
    final t = await TmdbService.instance.searchItem(parsed.title, isTv: true, year: parsed.year);
    if (t == null) return null;
    map['tv:$seriesId'] = t.id;
    await p.setString(_kTmdbOf, json.encode(map));
    return t.id;
  }

  /// Épisodes en cours sur Trakt : (série TMDB, saison, numéro, %, date).
  static Future<List<(int, int, int, double, DateTime?)>> episodePlayback() async {
    final d = await _api('GET', '/sync/playback/episodes?limit=50');
    if (d is! List) return const [];
    final out = <(int, int, int, double, DateTime?)>[];
    for (final e in d) {
      if (e is! Map) continue;
      final show = e['show'], ep = e['episode'];
      if (show is! Map || ep is! Map) continue;
      final ids = show['ids'];
      final id = ids is Map ? ids['tmdb'] : null;
      final season = ep['season'], number = ep['number'];
      if (id is! int || season is! int || number is! int) continue;
      out.add((
        id,
        season,
        number,
        (e['progress'] as num?)?.toDouble() ?? 0,
        DateTime.tryParse('${e['paused_at'] ?? ''}')?.toLocal(),
      ));
    }
    return out;
  }

  // ---- Suppression -------------------------------------------------------

  static const _kDismissed = 'trakt_dismissed_v1';

  /// Titres retirés à la main de « Continuer la lecture » (streamId → date) :
  /// Trakt ne doit pas les remettre au prochain lancement.
  static Future<Map<String, int>> dismissed() async {
    final p = await _prefs;
    try {
      return Map<String, int>.from(json.decode(p.getString(_kDismissed) ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// Appelé quand un film / épisode est retiré de l'historique.
  static Future<void> onRemoved(WatchHistory h) async {
    final p = await _prefs;
    final map = await dismissed();
    final now = DateTime.now().millisecondsSinceEpoch;
    map[h.streamId] = now;
    await p.setString(_kDismissed, json.encode(map));
    // Retenu aussi par film / épisode TMDB : une autre version du même film
    // (4K, autre langue) ne revient pas non plus par Trakt.
    Future<void> remember(String key) async {
      final m = await dismissed();
      m[key] = now;
      await p.setString(_kDismissed, json.encode(m));
    }
    try {
      if (h.contentType == ContentType.vod) {
        final tmdb = await _tmdbIdFor(h);
        if (tmdb != null) await remember('movie:$tmdb');
      } else if (h.contentType == ContentType.series) {
        final target = await _episodeTarget(h);
        if (target != null) {
          final show = ((target['show'] as Map)['ids'] as Map)['tmdb'];
          final ep = target['episode'] as Map;
          await remember('ep:$show:${ep['season']}:${ep['number']}');
        }
      }
    } catch (_) {}
    if (!await isConnected) return;
    // On efface aussi la position enregistrée chez Trakt.
    try {
      if (h.contentType == ContentType.vod) {
        final tmdb = await _tmdbIdFor(h);
        if (tmdb == null) return;
        final list = await _api('GET', '/sync/playback/movies?limit=100');
        if (list is! List) return;
        for (final e in list) {
          if (e is Map && ((e['movie'] as Map?)?['ids'] as Map?)?['tmdb'] == tmdb && e['id'] != null) {
            await _api('DELETE', '/sync/playback/${e['id']}');
          }
        }
      } else if (h.contentType == ContentType.series) {
        final target = await _episodeTarget(h);
        if (target == null) return;
        final show = ((target['show'] as Map)['ids'] as Map)['tmdb'];
        final ep = target['episode'] as Map;
        final list = await _api('GET', '/sync/playback/episodes?limit=100');
        if (list is! List) return;
        for (final e in list) {
          if (e is! Map) continue;
          final sid = ((e['show'] as Map?)?['ids'] as Map?)?['tmdb'];
          final epi = e['episode'] as Map?;
          if (sid == show && epi?['season'] == ep['season'] && epi?['number'] == ep['number'] && e['id'] != null) {
            await _api('DELETE', '/sync/playback/${e['id']}');
          }
        }
      }
    } catch (_) {}
  }

  // ---- Lecture : récupération ---------------------------------------------

  /// Films en cours sur Trakt (commencés sur un autre appareil).
  static Future<List<TraktEntry>> playback() async {
    final d = await _api('GET', '/sync/playback/movies?limit=50');
    if (d is! List) return const [];
    final out = <TraktEntry>[];
    for (final e in d) {
      if (e is! Map) continue;
      final id = ((e['movie'] as Map?)?['ids'] as Map?)?['tmdb'];
      if (id is! int) continue;
      out.add(TraktEntry(
        id,
        false,
        progress: (e['progress'] as num?)?.toDouble(),
        pausedAt: DateTime.tryParse('${e['paused_at'] ?? ''}')?.toLocal(),
      ));
    }
    return out;
  }

  static List<TraktEntry> _entries(dynamic d, bool isTv) {
    if (d is! List) return const [];
    final out = <TraktEntry>[];
    for (final e in d) {
      if (e is! Map) continue;
      final m = (e[isTv ? 'show' : 'movie'] ?? e) as Map?;
      final id = (m?['ids'] as Map?)?['tmdb'];
      if (id is int) out.add(TraktEntry(id, isTv));
    }
    return out;
  }

  /// Ta liste « À voir » sur Trakt.
  static Future<List<TraktEntry>> watchlist({required bool isTv}) async =>
      _entries(await _api('GET', '/sync/watchlist/${isTv ? 'shows' : 'movies'}/added'), isTv);

  /// Recommandations personnelles (selon ce que tu as regardé et noté).
  static Future<List<TraktEntry>> recommendations({required bool isTv}) async => _entries(
        await _api('GET', '/recommendations/${isTv ? 'shows' : 'movies'}?limit=40&ignore_collected=true'),
        isTv,
      );

  /// Ajoute un film / une série à la liste « À voir ».
  static Future<bool> addToWatchlist(int tmdbId, {required bool isTv}) async {
    final r = await _api('POST', '/sync/watchlist', body: {
      isTv ? 'shows' : 'movies': [
        {
          'ids': {'tmdb': tmdbId},
        },
      ],
    });
    return r != null;
  }
}
