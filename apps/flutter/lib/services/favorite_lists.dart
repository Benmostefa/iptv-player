import 'dart:convert';

import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/repositories/favorites_repository.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les deux listes de favoris : à regarder seul / en famille.
enum FavoriteList { solo, family }

/// Range chaque favori dans "Seul" et/ou "En famille" (stocké à part, par
/// titre : ça marche quel que soit l'abonnement).
class FavoriteLists {
  FavoriteLists._();

  static const _prefKey = 'favorite_lists_v1';
  static final Map<String, Set<FavoriteList>> _tags = {};
  static bool _loaded = false;

  /// Change à chaque modification (pour rafraîchir les écrans).
  static final ValueNotifier<int> revision = ValueNotifier(0);

  static final _repo = FavoritesRepository();

  static String keyFor(ContentType type, String name) {
    if (type == ContentType.liveStream) return 'live|${name.trim().toLowerCase()}';
    return '${type.name}|${TitleNormalizer.parse(name).key}';
  }

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null) return;
      final map = json.decode(raw) as Map<String, dynamic>;
      map.forEach((k, v) {
        if (v is List) {
          _tags[k] = {
            for (final l in FavoriteList.values)
              if (v.contains(l.name)) l,
          };
        }
      });
    } catch (e) {
      debugPrint('FavoriteLists load error: $e');
    }
  }

  /// Nombre de films / séries rangés dans Seul ou En famille.
  static int get count => _tags.values.where((v) => v.isNotEmpty).length;

  /// Relit les listes (après le chargement d'une sauvegarde).
  static Future<void> reload() async {
    _loaded = false;
    _tags.clear();
    await load();
    revision.value++;
  }

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefKey,
      json.encode(_tags.map((k, v) => MapEntry(k, v.map((e) => e.name).toList()))),
    );
    revision.value++;
  }

  /// Listes d'un favori. Un ancien favori sans liste compte comme "Seul".
  static Set<FavoriteList> listsOf(ContentType type, String name) {
    final t = _tags[keyFor(type, name)];
    return (t == null || t.isEmpty) ? {FavoriteList.solo} : t;
  }

  /// État actuel (favori ou pas, et dans quelles listes).
  static Future<Set<FavoriteList>> currentLists(ContentItem item) async {
    await load();
    if (!await _repo.isFavoriteItem(item)) return {};
    return listsOf(item.contentType, item.name);
  }

  /// Ajoute / retire le contenu d'une liste. Retiré des deux = plus favori.
  static Future<Set<FavoriteList>> toggle(ContentItem item, FavoriteList list) async {
    await load();
    final key = keyFor(item.contentType, item.name);
    final isFav = await _repo.isFavoriteItem(item);
    final lists = isFav ? {...listsOf(item.contentType, item.name)} : <FavoriteList>{};

    if (lists.contains(list)) {
      lists.remove(list);
    } else {
      lists.add(list);
    }

    if (lists.isEmpty) {
      if (isFav) await _repo.toggleFavorite(item); // retire
      _tags.remove(key);
    } else {
      if (!isFav) await _repo.addFavorite(item);
      _tags[key] = lists;
    }
    await _save();
    return lists;
  }

  static String label(FavoriteList l) => l == FavoriteList.family ? 'En famille' : 'Seul';
}
