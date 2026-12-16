import 'dart:async';

import 'package:another_iptv_player/models/content_type.dart' as model;
import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/repositories/favorites_repository.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/live_grouping.dart';
import 'package:another_iptv_player/services/tv_data_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Données envoyées à la télécommande du téléphone : chaînes favorites,
/// matchs du jour (avec les chaînes qui les diffusent), programme.
class RemoteData {
  RemoteData._();

  static (DateTime, List<Map<String, dynamic>>)? _matches;

  static String _logo(LiveStream l) =>
      l.streamIcon.isNotEmpty ? l.streamIcon : (TvData.logoFor(LiveGrouping.clean(l.name)) ?? '');

  static Map<String, dynamic> _channel(LiveStream l) => {
        'id': l.streamId,
        'name': LiveGrouping.clean(l.name),
        'logo': _logo(l),
      };

  /// Chaînes favorites (une seule version par chaîne).
  static Future<List<LiveStream>> favoriteChannels() async {
    final repo = AppState.xtreamCodeRepository;
    if (repo == null) return const [];
    final favs = await FavoritesRepository().getFavoritesByContentType(model.ContentType.liveStream);
    final out = <LiveStream>[];
    for (final f in favs) {
      final l = await repo.findLiveStreamById(f.streamId);
      if (l != null) out.add(l);
    }
    return [for (final (rep, _) in LiveGrouping.channels(out)) rep];
  }

  static Future<List<Map<String, dynamic>>> favorites() async =>
      [for (final l in await favoriteChannels()) _channel(l)];

  /// Programme en cours et suivant des chaînes favorites.
  static Future<List<Map<String, dynamic>>> guide() async {
    final channels = (await favoriteChannels()).take(40).toList();
    final out = List<Map<String, dynamic>?>.filled(channels.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < channels.length) {
        final i = next++;
        final l = channels[i];
        EpgProgram? now;
        EpgProgram? after;
        try {
          (now, after) = await TvData.nowNext(l.streamId);
        } catch (_) {}
        out[i] = {
          ..._channel(l),
          if (now != null)
            'now': {'title': now.title, 'start': now.start.toIso8601String(), 'end': now.end.toIso8601String()},
          if (after != null) 'next': {'title': after.title, 'start': after.start.toIso8601String()},
        };
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
    return [for (final m in out) if (m != null) m];
  }

  /// Chaînes de sport (bouquets « Sport » visibles), meilleure qualité.
  static Future<List<LiveStream>> _sportChannels() async {
    final repo = AppState.xtreamCodeRepository;
    if (repo == null) return const [];
    final prefs = await SharedPreferences.getInstance();
    final hidden = (prefs.getStringList('hidden_countries_v1') ?? const []).toSet();
    final cats = await repo.getLiveCategories() ?? const [];
    final sports = LiveGrouping.bouquets(cats)
        .where((b) => !hidden.contains(b.country) && LiveGrouping.themeOf(b.name).$1 == 'sport')
        .take(6);
    final all = <LiveStream>[];
    for (final b in sports) {
      for (final c in b.categoryIds) {
        all.addAll(await repo.getLiveChannelsByCategoryId(categoryId: c) ?? const []);
      }
      if (all.length > 160) break;
    }
    return [for (final (_, v) in LiveGrouping.channels(all)) v.first.stream].take(80).toList();
  }

  /// Matchs : aujourd'hui (en direct, à venir, terminés) puis les jours suivants.
  static Future<List<Map<String, dynamic>>> matches() async {
    final c = _matches;
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 10)) return c.$2;
    final events = await TvData.sportToday();
    final now = DateTime.now();
    bool today(SportEvent e) => e.time != null && e.time!.day == now.day && e.time!.month == now.month;
    final todays = events.where(today).toList();
    final channels = await TvData.channelsForMatches(todays, await _sportChannels());
    int rank(SportEvent e) => e.isLive ? 0 : (!e.isFinished ? 1 : 2);
    todays.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      return (a.time ?? now).compareTo(b.time ?? now);
    });
    final later = events.where((e) => !today(e) && (e.time?.isAfter(now) ?? false)).take(40);
    final out = [
      for (final e in [...todays, ...later])
        {
          'home': e.home.isEmpty ? e.name : e.home,
          'away': e.away,
          'homeBadge': e.homeBadge,
          'awayBadge': e.awayBadge,
          'homeScore': e.homeScore,
          'awayScore': e.awayScore,
          'league': e.league,
          'sport': e.sport,
          'time': e.time?.toIso8601String(),
          'end': e.end?.toIso8601String(),
          'live': e.isLive,
          'finished': e.isFinished,
          'today': today(e),
          'channels': [for (final l in channels[e] ?? const <LiveStream>[]) _channel(l)],
        },
    ];
    _matches = (DateTime.now(), out);
    return out;
  }
}
