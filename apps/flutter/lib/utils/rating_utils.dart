import 'dart:async';
import 'dart:convert';

import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';

/// Note du fournisseur sur 10 — la MÊME valeur partout (affiche, fiche film,
/// fiche série), pour que le raccourci sur la couverture corresponde.
double? providerRating(ContentItem item) {
  double? parse(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim().replaceAll(',', '.'));
  }

  double? r;
  double? r5;
  if (item.contentType == ContentType.vod) {
    r = parse(item.vodStream?.rating);
    r5 = item.vodStream?.rating5based;
  } else if (item.contentType == ContentType.series) {
    r = parse(item.seriesStream?.rating);
    r5 = item.seriesStream?.rating5based;
  }
  if (r != null && r > 0) return r > 10 ? 10 : r;
  if (r5 != null && r5 > 0) return r5 * 2;
  return null;
}

/// "7", "6.8"...
String formatRating(double r) =>
    r % 1 == 0 ? r.toStringAsFixed(0) : r.toStringAsFixed(1);

// ---- Note TMDB de secours ---------------------------------------------
// Quand le fournisseur ne donne pas de note, on garde celle de TMDB (trouvée
// lors d'une recherche, d'une saga, d'une fiche...) pour l'afficher partout.

final Map<String, double> _tmdbRatings = {};
bool _ratingsLoaded = false;
Timer? _saveTimer;
const _prefKey = 'tmdb_ratings_v1';

String _ratingKey(ContentItem item) =>
    '${item.contentType.name}|${TitleNormalizer.groupKey(item.name)}';

Future<void> loadTmdbRatings() async {
  if (_ratingsLoaded) return;
  _ratingsLoaded = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    if (raw == null) return;
    (json.decode(raw) as Map<String, dynamic>).forEach((k, v) {
      if (v is num) _tmdbRatings[k] = v.toDouble();
    });
  } catch (_) {}
}

void rememberTmdbRating(ContentItem item, double vote) {
  if (vote <= 0) return;
  final rounded = (vote * 10).round() / 10;
  final key = _ratingKey(item);
  if (_tmdbRatings[key] == rounded) return;
  _tmdbRatings[key] = rounded;
  _saveTimer?.cancel();
  _saveTimer = Timer(const Duration(seconds: 3), () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, json.encode(_tmdbRatings));
    } catch (_) {}
  });
}

/// Note affichée : celle du fournisseur, sinon celle de TMDB si on la connaît.
double? displayRating(ContentItem item) =>
    providerRating(item) ?? _tmdbRatings[_ratingKey(item)];
