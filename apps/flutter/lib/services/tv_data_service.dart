import 'dart:convert';
import 'dart:io';

import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Un programme du guide.
class EpgProgram {
  final String title;
  final String description;
  final DateTime start;
  final DateTime end;
  final bool hasArchive;
  const EpgProgram(this.title, this.description, this.start, this.end, this.hasArchive);

  bool get isNow {
    final n = DateTime.now();
    return !n.isBefore(start) && n.isBefore(end);
  }

  bool get isPast => DateTime.now().isAfter(end);
  String get hours => '${_hm(start)}–${_hm(end)}';
  static String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// Un match du jour (TheSportsDB).
class SportEvent {
  final String name;
  final String league;
  final String sport;
  final DateTime? time;
  final String badge;
  final String home;
  final String away;
  final String homeBadge;
  final String awayBadge;
  final String? homeScore;
  final String? awayScore;
  final String status;
  const SportEvent(
    this.name,
    this.league,
    this.sport,
    this.time,
    this.badge, {
    this.home = '',
    this.away = '',
    this.homeBadge = '',
    this.awayBadge = '',
    this.homeScore,
    this.awayScore,
    this.status = '',
  });

  DateTime? get end => time?.add(Duration(minutes: sport == 'Soccer' ? 110 : (sport == 'Basketball' ? 150 : 120)));

  bool get isFinished {
    final s = status.toLowerCase();
    if (s.contains('ft') || s.contains('finished') || s.contains('aet') || s.contains('pen')) return true;
    final e = end;
    return e != null && DateTime.now().isAfter(e);
  }

  bool get isLive {
    if (isFinished) return false;
    final t = time;
    if (t == null) return false;
    final n = DateTime.now();
    return n.isAfter(t) && n.isBefore(t.add(const Duration(minutes: 115)));
  }
}

/// Données TV venues d'internet : guide du fournisseur (programmes, replay),
/// logos iptv-org, matchs du jour TheSportsDB.
class TvData {
  TvData._();

  static final _client = http.Client();

  static String get _base {
    var b = (AppState.currentPlaylist?.url ?? '').trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  static Map<String, String> get _auth => {
        'username': AppState.currentPlaylist?.username ?? '',
        'password': AppState.currentPlaylist?.password ?? '',
      };

  static String _dec(dynamic v) {
    final s = '${v ?? ''}';
    try {
      return utf8.decode(base64.decode(s));
    } catch (_) {
      return s;
    }
  }

  static DateTime? _time(dynamic ts, dynamic text) {
    final n = int.tryParse('${ts ?? ''}');
    if (n != null && n > 0) return DateTime.fromMillisecondsSinceEpoch(n * 1000);
    return DateTime.tryParse('${text ?? ''}');
  }

  // ---- Guide des programmes (fournisseur) -----------------------------------

  static final Map<String, (DateTime, List<EpgProgram>)> _epg = {};

  /// Programmes d'aujourd'hui (passés compris, pour le replay).
  static Future<List<EpgProgram>> programs(String streamId, {bool full = true}) async {
    final c = _epg[streamId];
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 15)) return c.$2;
    final out = <EpgProgram>[];
    try {
      final uri = Uri.parse('$_base/player_api.php').replace(queryParameters: {
        ..._auth,
        'action': full ? 'get_simple_data_table' : 'get_short_epg',
        'stream_id': streamId,
        if (!full) 'limit': '4',
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      final j = json.decode(utf8.decode(res.bodyBytes));
      final list = j is Map ? j['epg_listings'] : null;
      if (list is List) {
        for (final e in list) {
          if (e is! Map) continue;
          final start = _time(e['start_timestamp'], e['start']);
          final end = _time(e['stop_timestamp'], e['end'] ?? e['stop']);
          if (start == null || end == null) continue;
          out.add(EpgProgram(
            _dec(e['title']),
            _dec(e['description']),
            start,
            end,
            '${e['has_archive']}' == '1',
          ));
        }
      }
    } catch (e) {
      debugPrint('Guide : $e');
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    // Seulement aujourd'hui et la nuit qui suit.
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day);
    final to = from.add(const Duration(days: 1, hours: 6));
    final kept = out.where((p) => p.end.isAfter(from) && p.start.isBefore(to)).toList();
    _epg[streamId] = (DateTime.now(), kept);
    return kept;
  }

  /// Programme en cours et suivant.
  static Future<(EpgProgram?, EpgProgram?)> nowNext(String streamId) async {
    final list = await programs(streamId, full: false);
    final now = DateTime.now();
    final i = list.indexWhere((p) => p.end.isAfter(now));
    if (i < 0) return (null, null);
    return (list[i], i + 1 < list.length ? list[i + 1] : null);
  }

  /// Adresse du replay d'un programme passé (chaînes avec archive).
  static String replayUrl(LiveStream l, EpgProgram p) {
    final a = _auth;
    final minutes = p.end.difference(p.start).inMinutes.clamp(1, 600);
    String two(int v) => v.toString().padLeft(2, '0');
    final s = p.start;
    final start = '${s.year}-${two(s.month)}-${two(s.day)}:${two(s.hour)}-${two(s.minute)}';
    return '$_base/timeshift/${a['username']}/${a['password']}/$minutes/$start/${l.streamId}.ts';
  }

  /// Chaîne qui diffuse le match : programme du guide qui cite une des
  /// équipes, à l'heure du match.
  static Future<Map<SportEvent, List<LiveStream>>> channelsForMatches(
    List<SportEvent> events,
    List<LiveStream> sportChannels,
  ) async {
    String n(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'\b(fc|cf|ac|sc|as|ssc|afc|rc|cd|club|de|united|city)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final progs = <LiveStream, List<EpgProgram>>{};
    final queue = [...sportChannels.take(60)];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final c = queue.removeLast();
        progs[c] = await programs(c.streamId);
      }
    }
    await Future.wait(List.generate(4, (_) => worker()));
    final out = <SportEvent, List<LiveStream>>{};
    for (final e in events) {
      final t = e.time;
      final words = [n(e.home), n(e.away)].where((w) => w.length >= 3).toList();
      if (t == null || words.isEmpty) continue;
      for (final entry in progs.entries) {
        final hit = entry.value.any((p) {
          if (p.end.isBefore(t) || p.start.isAfter(t.add(const Duration(minutes: 30)))) return false;
          final title = n('${p.title} ${p.description}');
          return words.any((w) => title.contains(w) || title.contains(w.split(' ').first));
        });
        if (hit) out.putIfAbsent(e, () => []).add(entry.key);
      }
    }
    return out;
  }

  // ---- Logos iptv-org ---------------------------------------------------------

  static Map<String, String>? _logos;
  static Future<void>? _logosLoading;
  static final ValueNotifier<int> logosReady = ValueNotifier(0);

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\b(hd|fhd|uhd|4k|sd|hevc|tv)\b'), '')
      .replaceAll(RegExp(r'[^a-z0-9+]'), '');

  /// Logo pour une chaîne sans logo (ou null si inconnu / pas encore prêt).
  static String? logoFor(String name) {
    final m = _logos;
    if (m == null) {
      _logosLoading ??= _loadLogos();
      return null;
    }
    return m[_norm(name)];
  }

  static Future<void> _loadLogos() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final cache = File('${dir.path}/iptv_org_logos.json');
      if (await cache.exists() &&
          DateTime.now().difference(await cache.lastModified()) < const Duration(days: 7)) {
        _logos = Map<String, String>.from(json.decode(await cache.readAsString()) as Map);
      } else {
        final ch = await _client.get(Uri.parse('https://iptv-org.github.io/api/channels.json')).timeout(const Duration(seconds: 60));
        final lg = await _client.get(Uri.parse('https://iptv-org.github.io/api/logos.json')).timeout(const Duration(seconds: 60));
        final map = await compute(_buildLogoMap, [ch.body, lg.body]);
        _logos = map;
        await cache.writeAsString(json.encode(map));
      }
      logosReady.value++;
    } catch (e) {
      debugPrint('Logos iptv-org : $e');
      _logos = const {};
    }
  }

  static Map<String, String> _buildLogoMap(List<String> bodies) {
    final channels = json.decode(bodies[0]) as List;
    final logos = json.decode(bodies[1]) as List;
    final byId = <String, String>{};
    for (final l in logos) {
      if (l is! Map) continue;
      final id = '${l['channel']}';
      final url = '${l['url'] ?? ''}';
      if (url.isEmpty) continue;
      // Préférer un logo sans « feed » particulier, au format PNG.
      if (!byId.containsKey(id) || (l['feed'] == null && '${l['format']}'.toUpperCase() == 'PNG')) byId[id] = url;
    }
    final out = <String, String>{};
    for (final c in channels) {
      if (c is! Map || c['is_nsfw'] == true) continue;
      final url = byId['${c['id']}'];
      if (url == null) continue;
      final names = [c['name'], ...?(c['alt_names'] as List?)];
      for (final n in names) {
        final k = _norm('$n');
        if (k.length >= 2) out.putIfAbsent(k, () => url);
      }
    }
    return out;
  }

  // ---- Matchs du jour (TheSportsDB, clé gratuite) ----------------------------

  static (DateTime, List<SportEvent>)? _sport;

  /// Matchs d'aujourd'hui (tous les sports) et des 6 jours suivants
  /// (football, basket, combat).
  static Future<List<SportEvent>> sportToday() async {
    final c = _sport;
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 20)) return c.$2;
    final now = DateTime.now();
    final jobs = <(String, String)>[];
    for (var d = 0; d < 7; d++) {
      final day = now.add(Duration(days: d));
      final ds = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      final sports = d == 0
          ? const ['Soccer', 'Basketball', 'Fighting', 'Motorsport', 'Tennis', 'Rugby']
          : const ['Soccer', 'Basketball', 'Fighting'];
      for (final sp in sports) {
        jobs.add((ds, sp));
      }
    }
    final out = <SportEvent>[];
    Future<void> worker() async {
      while (jobs.isNotEmpty) {
        final (ds, sport) = jobs.removeAt(0);
        try {
          final res = await _client
              .get(Uri.parse('https://www.thesportsdb.com/api/v1/json/123/eventsday.php?d=$ds&s=$sport'))
              .timeout(const Duration(seconds: 10));
          final j = json.decode(utf8.decode(res.bodyBytes));
          final list = j is Map ? j['events'] : null;
          if (list is! List) continue;
          for (final e in list) {
            if (e is! Map) continue;
            DateTime? t;
            final ts = '${e['strTimestamp'] ?? ''}';
            if (ts.isNotEmpty) t = DateTime.tryParse(ts.endsWith('Z') || ts.contains('+') ? ts : '${ts}Z')?.toLocal();
            String? str(dynamic v) => v == null || '$v' == 'null' || '$v'.isEmpty ? null : '$v';
            out.add(SportEvent(
              '${e['strEvent'] ?? ''}',
              '${e['strLeague'] ?? ''}',
              sport,
              t,
              str(e['strLeagueBadge']) ?? '',
              home: str(e['strHomeTeam']) ?? '',
              away: str(e['strAwayTeam']) ?? '',
              homeBadge: str(e['strHomeTeamBadge']) ?? '',
              awayBadge: str(e['strAwayTeamBadge']) ?? '',
              homeScore: str(e['intHomeScore']),
              awayScore: str(e['intAwayScore']),
              status: str(e['strStatus']) ?? '',
            ));
          }
        } catch (_) {}
      }
    }
    await Future.wait(List.generate(4, (_) => worker()));
    out.sort((a, b) => (a.time ?? DateTime(2100)).compareTo(b.time ?? DateTime(2100)));
    _sport = (DateTime.now(), out);
    return out;
  }
}
