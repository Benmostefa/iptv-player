import 'dart:convert';

import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/provider_tmdb_index.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/services/trakt_service.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Ce qui est en train de jouer, côté TMDB : film, ou épisode d'une série.
class PlayingTarget {
  final int tmdbId;
  final bool isTv;
  final int? season;
  final int? episode;
  const PlayingTarget(this.tmdbId, this.isTv, [this.season, this.episode]);
}

/// Un passage à sauter (intro, récapitulatif, générique de fin), en ms.
class SkipSegment {
  final String kind; // intro | recap | credits
  final int startMs;
  final int endMs;
  const SkipSegment(this.kind, this.startMs, this.endMs);

  String get label => switch (kind) {
        'intro' => "Passer l'intro",
        'recap' => 'Passer le récap',
        _ => 'Passer le générique',
      };
}

/// Un sous-titre trouvé en ligne (SubDL).
class OnlineSubtitle {
  final String name;
  final String language;
  final String url;
  const OnlineSubtitle(this.name, this.language, this.url);
}

/// Extras de lecture : passer l'intro / le générique (TheIntroDB, sans clé)
/// et sous-titres en ligne (SubDL, clé gratuite).
class PlaybackExtras {
  PlaybackExtras._();

  static final _client = http.Client();
  static final Map<String, PlayingTarget?> _targets = {};

  /// Film ou épisode TMDB correspondant au contenu lu.
  static Future<PlayingTarget?> targetOf(ContentItem item) async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return null;
    final cacheKey = '${item.contentType.name}|${item.id}';
    if (_targets.containsKey(cacheKey)) return _targets[cacheKey];
    PlayingTarget? out;
    try {
      if (item.contentType == ContentType.vod) {
        final known = ProviderTmdbIndex.tmdbOf(item.id, isTv: false);
        if (known != null) {
          out = PlayingTarget(known, false);
        } else {
          final p = TitleNormalizer.parse(item.name);
          final t = await TmdbService.instance.searchItem(p.title, isTv: false, year: p.year);
          if (t != null) out = PlayingTarget(t.id, false);
        }
      } else if (item.contentType == ContentType.series) {
        final db = getIt<AppDatabase>();
        final ep = await db.findEpisodesById(item.id, playlist.id);
        if (ep != null) {
          final show = await TraktService.showTmdbId(playlist.id, ep.seriesId);
          if (show != null) out = PlayingTarget(show, true, ep.season, ep.episodeNum);
        }
      }
    } catch (e) {
      debugPrint('PlaybackExtras target: $e');
    }
    return _targets[cacheKey] = out;
  }

  // ---- Passer l'intro (TheIntroDB) ---------------------------------------

  static final Map<String, List<SkipSegment>> _segments = {};

  static Future<List<SkipSegment>> segments(PlayingTarget t, Duration duration) async {
    final durMs = duration.inMilliseconds;
    final key = '${t.isTv}|${t.tmdbId}|${t.season}|${t.episode}|${durMs ~/ 60000}';
    final cached = _segments[key];
    if (cached != null) return cached;
    final out = <SkipSegment>[];
    try {
      final q = {
        'tmdb_id': '${t.tmdbId}',
        if (t.isTv && t.season != null && t.episode != null) ...{
          'season': '${t.season}',
          'episode': '${t.episode}',
        },
        if (durMs > 0) 'duration_ms': '$durMs',
      };
      final res = await _client
          .get(Uri.https('api.theintrodb.org', '/v3/media', q))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data is Map) {
          for (final kind in const ['intro', 'recap', 'credits']) {
            final list = data[kind];
            if (list is! List) continue;
            for (final s in list) {
              if (s is! Map) continue;
              final seg = _clean(kind, _ms(s['start_ms']), _ms(s['end_ms']), durMs);
              if (seg != null) out.add(seg);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('TheIntroDB: $e');
    }
    return _segments[key] = out;
  }

  static int? _ms(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

  /// Données saisies par la communauté : on ne garde que ce qui est plausible.
  static SkipSegment? _clean(String kind, int? start, int? end, int dur) {
    final d = dur > 0 ? dur : 1 << 40;
    if (kind == 'credits') {
      if (start == null) return null;
      final e = end ?? d;
      if (e - start < 5000) return null;
      if (dur > 0 && (start < dur * 0.75 || start >= dur)) return null;
      return SkipSegment(kind, start, e < d ? e : d);
    }
    if (end == null) return null;
    final s = start ?? 0;
    final len = end - s;
    if (len < 5000 || len > (kind == 'intro' ? 180000 : 240000)) return null;
    if (end > d + 5000) return null;
    if (dur > 0 && s > dur * (kind == 'intro' ? 0.5 : 0.35)) return null;
    return SkipSegment(kind, s, end < d ? end : d);
  }

  // ---- Sous-titres en ligne (SubDL) ---------------------------------------

  static const _subdlKeyPref = 'subdl_api_key';
  static const _choicePref = 'online_subtitle_choice_v1';

  static Future<String?> subdlKey() async {
    final p = await SharedPreferences.getInstance();
    final k = p.getString(_subdlKeyPref);
    return (k == null || k.isEmpty) ? null : k;
  }

  static Future<void> setSubdlKey(String? key) async {
    final p = await SharedPreferences.getInstance();
    if (key == null || key.isEmpty) {
      await p.remove(_subdlKeyPref);
    } else {
      await p.setString(_subdlKeyPref, key);
    }
  }

  /// null si la clé est bonne, sinon le message d'erreur.
  static Future<String?> testSubdlKey(String key) async {
    try {
      final res = await _client
          .get(Uri.https('api.subdl.com', '/api/v1/subtitles', {
            'api_key': key,
            'tmdb_id': '603',
            'type': 'movie',
            'languages': 'FR',
            'subs_per_page': '1',
          }))
          .timeout(const Duration(seconds: 10));
      final data = json.decode(res.body);
      if (data is Map && data['status'] == true) return null;
      return (data is Map ? '${data['error'] ?? ''}' : '').trim().isEmpty
          ? 'Clé refusée par SubDL.'
          : 'SubDL : ${data['error']}';
    } catch (_) {
      return 'SubDL ne répond pas. Vérifie ta connexion.';
    }
  }

  static Future<List<OnlineSubtitle>> searchSubtitles(
    PlayingTarget t, {
    String languages = 'FR,EN',
  }) async {
    final key = await subdlKey();
    if (key == null) throw StateError('no_key');
    final res = await _client
        .get(Uri.https('api.subdl.com', '/api/v1/subtitles', {
          'api_key': key,
          'tmdb_id': '${t.tmdbId}',
          'type': t.isTv ? 'tv' : 'movie',
          if (t.isTv && t.season != null) 'season_number': '${t.season}',
          if (t.isTv && t.episode != null) 'episode_number': '${t.episode}',
          'languages': languages,
          'subs_per_page': '30',
        }))
        .timeout(const Duration(seconds: 12));
    final data = json.decode(res.body);
    if (data is! Map || data['status'] != true) return const [];
    final list = data['subtitles'];
    if (list is! List) return const [];
    return [
      for (final s in list)
        if (s is Map && s['url'] is String)
          OnlineSubtitle(
            '${s['release_name'] ?? s['name'] ?? 'Sous-titre'}',
            '${s['lang'] ?? s['language'] ?? ''}'.toUpperCase(),
            s['url'] as String,
          ),
    ];
  }

  /// Télécharge le sous-titre et renvoie son texte (SRT / ASS / VTT).
  static Future<String?> download(OnlineSubtitle s, {int? episode}) async {
    final url = s.url.startsWith('http') ? s.url : 'https://dl.subdl.com${s.url}';
    final res = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return null;
    final bytes = res.bodyBytes;
    // Fichier zip (le cas habituel) : le premier sous-titre du bon épisode.
    if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      final archive = ZipDecoder().decodeBytes(bytes);
      final files = archive.files
          .where((f) => f.isFile && RegExp(r'\.(srt|ass|ssa|vtt)$', caseSensitive: false).hasMatch(f.name))
          .toList();
      if (files.isEmpty) return null;
      var pick = files.first;
      if (episode != null && files.length > 1) {
        final re = RegExp('(e|x|episode ?)0*$episode(?!\\d)', caseSensitive: false);
        pick = files.firstWhere((f) => re.hasMatch(f.name), orElse: () => files.first);
      }
      return _decode(pick.content as List<int>);
    }
    return _decode(bytes);
  }

  static String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return latin1.decode(bytes, allowInvalid: true);
    }
  }

  /// Le sous-titre choisi revient tout seul la fois suivante.
  static Future<void> rememberChoice(ContentItem item, OnlineSubtitle s) async {
    final p = await SharedPreferences.getInstance();
    final map = Map<String, dynamic>.from(json.decode(p.getString(_choicePref) ?? '{}') as Map);
    map['${item.contentType.name}|${item.id}'] = {'n': s.name, 'l': s.language, 'u': s.url};
    if (map.length > 500) map.remove(map.keys.first);
    await p.setString(_choicePref, json.encode(map));
  }

  static Future<OnlineSubtitle?> rememberedChoice(ContentItem item) async {
    final p = await SharedPreferences.getInstance();
    final map = json.decode(p.getString(_choicePref) ?? '{}');
    final e = map is Map ? map['${item.contentType.name}|${item.id}'] : null;
    if (e is! Map) return null;
    return OnlineSubtitle('${e['n']}', '${e['l']}', '${e['u']}');
  }
}
