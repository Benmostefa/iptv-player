import 'package:another_iptv_player/services/profile_service.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/favorite_lists.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/services/omdb_service.dart';
import 'package:another_iptv_player/services/fanart_service.dart';
import 'package:another_iptv_player/services/provider_directory.dart';
import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sauvegarde dans un fichier : favoris (Seul / En famille), favoris de
/// l'appli, reprise de lecture et clés TMDB / OMDb. Le fichier peut être
/// rechargé sur un autre appareil (PC ↔ Android) ou après réinstallation.
class BackupService {
  BackupService._();

  static const _prefKeys = [
    'favorite_lists_v1',
    'tmdb_api_key',
    'omdb_api_key',
    'tmdb_ratings_v1',
    'fanart_api_key',
    'trakt_client_id',
    'trakt_client_secret',
    'known_providers_v1',
    'subdl_api_key',
    'profiles_v1',
  ];

  static AppDatabase get _db => getIt<AppDatabase>();

  /// Abonnement d'ici, en gardant le profil d'origine ("~p123").
  static String _withProfile(String playlistId, String stored) {
    final i = stored.indexOf('~');
    return i < 0 ? playlistId : '$playlistId${stored.substring(i)}';
  }

  /// Crée le fichier de sauvegarde. Renvoie un message pour l'utilisateur,
  /// ou null si l'utilisateur a annulé.
  static Future<String?> export() async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return 'Ouvre d\'abord ton abonnement.';
    final prefs = await SharedPreferences.getInstance();
    // Tous les abonnements (anciens compris) : tes favoris ne sont pas
    // forcément rangés sous l'abonnement ouvert aujourd'hui.
    final allFav = await _db.select(_db.favorites).get();
    final favorites = <FavoritesData>[];
    final seenFav = <String>{};
    for (final f in allFav..sort((a, b) => (a.playlistId == playlist.id ? 0 : 1).compareTo(b.playlistId == playlist.id ? 0 : 1))) {
      if (seenFav.add('${f.contentType}|${f.streamId}|${f.episodeId ?? ''}')) favorites.add(f);
    }
    final allHist = await (_db.select(_db.watchHistories)
          ..orderBy([(t) => OrderingTerm.desc(t.lastWatched)]))
        .get();
    final history = <WatchHistoriesData>[];
    final seenHist = <String>{};
    for (final h in allHist) {
      if (seenHist.add(h.streamId)) history.add(h);
    }
    final data = {
      'app': 'iptv_player',
      'version': 1,
      'date': DateTime.now().toIso8601String(),
      'prefs': {
        for (final k in _prefKeys)
          if (prefs.get(k) != null) k: prefs.get(k),
      },
      'favorites': [for (final f in favorites) f.toJson()],
      'history': [for (final h in history) h.toJson()],
    };
    final bytes = Uint8List.fromList(utf8.encode(json.encode(data)));
    final d = DateTime.now();
    final name =
        'iptv-sauvegarde-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.json';

    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Enregistrer la sauvegarde',
      fileName: name,
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: bytes, // Android / iOS : écrit directement par le système
    );
    if (path == null) return null;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    return 'Sauvegarde enregistrée : ${favorites.length} favoris, '
        '${history.length} films/épisodes en cours.';
  }

  /// Recharge un fichier de sauvegarde (fusionné avec ce qui existe déjà).
  static Future<String?> import() async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return 'Ouvre d\'abord ton abonnement.';
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choisir le fichier de sauvegarde',
      type: FileType.any,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final f = picked.files.first;
    final bytes = f.bytes ?? (f.path != null ? await File(f.path!).readAsBytes() : null);
    if (bytes == null) return 'Impossible de lire ce fichier.';

    final Map<String, dynamic> data;
    try {
      data = json.decode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (data['app'] != 'iptv_player') throw const FormatException();
    } catch (_) {
      return 'Ce fichier n\'est pas une sauvegarde de l\'appli.';
    }

    // 1. Réglages et listes Seul / En famille (fusion).
    final prefs = await SharedPreferences.getInstance();
    final p = (data['prefs'] as Map?) ?? const {};
    for (final entry in p.entries) {
      final k = entry.key as String;
      final v = entry.value;
      if (k == 'favorite_lists_v1' && v is String) {
        final mine = json.decode(prefs.getString(k) ?? '{}') as Map<String, dynamic>;
        final theirs = json.decode(v) as Map<String, dynamic>;
        theirs.forEach((key, lists) {
          final merged = <dynamic>{...(mine[key] as List? ?? const []), ...(lists as List)};
          mine[key] = merged.toList();
        });
        await prefs.setString(k, json.encode(mine));
      } else if (k == 'tmdb_ratings_v1' && v is String) {
        final mine = json.decode(prefs.getString(k) ?? '{}') as Map<String, dynamic>;
        mine.addAll(json.decode(v) as Map<String, dynamic>);
        await prefs.setString(k, json.encode(mine));
      } else if (k == 'tmdb_api_key' && v is String) {
        if ((await TmdbService.instance.getApiKey()) == null) {
          await TmdbService.instance.setApiKey(v);
        }
      } else if (k == 'known_providers_v1' && v is String) {
        try {
          for (final m in json.decode(v) as List) {
            if (m is Map && m['url'] is String) {
              await ProviderDirectory.remember('${m['name'] ?? ''}', m['url'] as String);
            }
          }
        } catch (_) {}
      } else if (k == 'fanart_api_key' && v is String) {
        if ((await FanartService.instance.getApiKey()) == null) {
          await FanartService.instance.setApiKey(v);
        }
      } else if (k == 'profiles_v1' && v is String) {
        // Profils : repris seulement s'il n'y en a pas encore ici.
        if (!ProfileService.hasSeveral) {
          await prefs.setString(k, v);
          await ProfileService.reload();
        }
      } else if ((k == 'trakt_client_id' || k == 'trakt_client_secret' || k == 'subdl_api_key') && v is String) {
        if ((prefs.getString(k) ?? '').isEmpty) await prefs.setString(k, v);
      } else if (k == 'omdb_api_key' && v is String) {
        if ((await OmdbService.instance.getApiKey()) == null) {
          await OmdbService.instance.setApiKey(v);
        }
      }
    }

    // 2. Favoris de l'appli : rattachés à l'abonnement ouvert ici.
    var favCount = 0;
    for (final raw in (data['favorites'] as List? ?? const [])) {
      try {
        final src = FavoritesData.fromJson(Map<String, dynamic>.from(raw as Map));
        final fav = src.copyWith(playlistId: _withProfile(playlist.id, src.playlistId));
        final exists = await (_db.select(_db.favorites)
              ..where((t) =>
                  t.playlistId.equals(fav.playlistId) &
                  t.streamId.equals(fav.streamId) &
                  t.contentType.equals(fav.contentType)))
            .getSingleOrNull();
        if (exists != null) continue;
        await _db.into(_db.favorites).insertOnConflictUpdate(fav);
        favCount++;
      } catch (_) {}
    }

    // 3. Reprise de lecture : on garde la plus récente des deux.
    var histCount = 0;
    for (final raw in (data['history'] as List? ?? const [])) {
      try {
        final src = WatchHistoriesData.fromJson(Map<String, dynamic>.from(raw as Map));
        final h = src.copyWith(playlistId: _withProfile(playlist.id, src.playlistId));
        final mine = await (_db.select(_db.watchHistories)
              ..where((t) => t.playlistId.equals(h.playlistId) & t.streamId.equals(h.streamId)))
            .getSingleOrNull();
        if (mine != null && !mine.lastWatched.isBefore(h.lastWatched)) continue;
        await _db.into(_db.watchHistories).insertOnConflictUpdate(h);
        histCount++;
      } catch (_) {}
    }

    await FavoriteLists.reload();
    return 'Sauvegarde chargée : $favCount favoris ajoutés, '
        '$histCount reprises de lecture mises à jour.';
  }
}
