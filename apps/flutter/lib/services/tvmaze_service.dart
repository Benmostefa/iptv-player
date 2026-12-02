import 'dart:convert';

import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;

/// Un épisode annoncé ou sorti (TVmaze).
class TvEpisode {
  final int season;
  final int number;
  final String? name;
  final DateTime? airdate;
  const TvEpisode(this.season, this.number, this.name, this.airdate);

  String get code => 'S${season.toString().padLeft(2, '0')}E${number.toString().padLeft(2, '0')}';
}

/// Infos d'une série chez TVmaze : dernier et prochain épisode.
class TvShowInfo {
  final String? status; // Running, Ended...
  final TvEpisode? previous;
  final TvEpisode? next;
  const TvShowInfo(this.status, this.previous, this.next);

  /// Épisode sorti ces [days] derniers jours.
  bool hasNewEpisode([int days = 7]) {
    final d = previous?.airdate;
    if (d == null) return false;
    final diff = DateTime.now().difference(d).inDays;
    return diff >= 0 && diff <= days;
  }
}

/// TVmaze (gratuit, sans clé) : calendrier des épisodes des séries.
class TvmazeService {
  TvmazeService._();

  static final http.Client _client = http.Client();
  static final Map<String, Future<TvShowInfo?>> _cache = {};

  /// Séries (clé de nom normalisée) qui ont un nouvel épisode cette semaine.
  /// Sert au badge « Nouvel épisode » sur les couvertures.
  static final ValueNotifier<Set<String>> newEpisodes = ValueNotifier(<String>{});

  static String keyOf(String name) => TitleNormalizer.parse(name).key;

  static TvEpisode? _episode(dynamic e) {
    if (e is! Map) return null;
    final s = e['season'], n = e['number'];
    if (s is! int || n is! int) return null;
    return TvEpisode(s, n, e['name'] as String?, DateTime.tryParse('${e['airdate'] ?? ''}'));
  }

  /// Dernier / prochain épisode d'une série d'après son nom.
  static Future<TvShowInfo?> show(String rawName) {
    final parsed = TitleNormalizer.parse(rawName);
    final query = parsed.title;
    return _cache[parsed.key] ??= () async {
      try {
        final uri = Uri.parse('https://api.tvmaze.com/singlesearch/shows').replace(queryParameters: {
          'q': query,
          'embed[]': ['previousepisode', 'nextepisode'],
        });
        final res = await _client.get(uri).timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) return null;
        final data = json.decode(utf8.decode(res.bodyBytes));
        if (data is! Map) return null;
        // Même année de début si on la connaît (évite les homonymes).
        final premiered = '${data['premiered'] ?? ''}';
        if (parsed.year != null && premiered.length >= 4) {
          final y = int.tryParse(premiered.substring(0, 4));
          final py = int.tryParse(parsed.year!);
          if (y != null && py != null && (y - py).abs() > 1) return null;
        }
        final emb = data['_embedded'];
        final info = TvShowInfo(
          data['status'] as String?,
          _episode(emb is Map ? emb['previousepisode'] : null),
          _episode(emb is Map ? emb['nextepisode'] : null),
        );
        if (info.hasNewEpisode()) {
          newEpisodes.value = {...newEpisodes.value, parsed.key};
        }
        return info;
      } catch (_) {
        return null;
      }
    }();
  }
}
