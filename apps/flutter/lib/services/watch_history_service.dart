import 'package:another_iptv_player/services/profile_service.dart';
import 'package:another_iptv_player/services/trakt_service.dart';
import 'package:drift/drift.dart';
import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/watch_history.dart';
import 'package:another_iptv_player/services/service_locator.dart';

class WatchHistoryService {
  final _database = getIt<AppDatabase>();

  WatchHistoryService();

  // Chaque profil a son historique : l'identifiant d'abonnement est
  // enregistré "abonnement~profil" (inchangé pour le profil principal).
  static String _s(String playlistId) => ProfileService.scope(playlistId);

  static WatchHistory _out(WatchHistory h) {
    h.playlistId = ProfileService.baseOf(h.playlistId);
    return h;
  }

  Future<void> saveWatchHistory(WatchHistory history) async {
    // Trakt suit le profil principal (le compte Trakt de l'appareil).
    if (ProfileService.active.value.isMain) TraktService.onProgress(history);
    final base = history.playlistId;
    history.playlistId = _s(base);
    try {
      await _database
          .into(_database.watchHistories)
          .insertOnConflictUpdate(history.toDriftCompanion());
    } finally {
      history.playlistId = ProfileService.baseOf(base);
    }
  }

  Future<WatchHistory?> getWatchHistory(
    String playlistId,
    String streamId,
  ) async {
    final query = _database.select(_database.watchHistories)
      ..where(
        (tbl) =>
            tbl.playlistId.equals(_s(playlistId)) & tbl.streamId.equals(streamId),
      );

    final result = await query.getSingleOrNull();
    return result != null ? _out(WatchHistory.fromDrift(result)) : null;
  }

  Future<List<WatchHistory>> getWatchHistoryByPlaylist(
    String playlistId,
  ) async {
    final query = _database.select(_database.watchHistories)
      ..where((tbl) => tbl.playlistId.equals(_s(playlistId)))
      ..orderBy([(tbl) => OrderingTerm.desc(tbl.lastWatched)]);

    final results = await query.get();
    return results.map((data) => _out(WatchHistory.fromDrift(data))).toList();
  }

  Future<List<WatchHistory>> getWatchHistoryByContentType(
    ContentType contentType, String playlistId
  ) async {
    final query = _database.select(_database.watchHistories)
      ..where((tbl) => tbl.contentType.equals(contentType.index) & tbl.playlistId.equals(_s(playlistId)))
      ..orderBy([(tbl) => OrderingTerm.desc(tbl.lastWatched)]);

    final results = await query.get();
    return results.map((data) => _out(WatchHistory.fromDrift(data))).toList();
  }

  Future<List<WatchHistory>> getRecentlyWatched(
    String playlistId, {
    int limit = 10,
  }) async {
    final query = _database.select(_database.watchHistories)
      ..where((tbl) => tbl.playlistId.equals(_s(playlistId)))
      ..orderBy([(tbl) => OrderingTerm.desc(tbl.lastWatched)])
      ..limit(limit);

    final results = await query.get();
    return results.map((data) => _out(WatchHistory.fromDrift(data))).toList();
  }

  Future<List<WatchHistory>> getContinueWatching(String playlistId) async {
    final query = _database.select(_database.watchHistories)
      ..where(
        (tbl) =>
            tbl.watchDuration.isNotNull() &
            tbl.totalDuration.isNotNull() &
            tbl.playlistId.equals(_s(playlistId)),
      )
      ..orderBy([(tbl) => OrderingTerm.desc(tbl.lastWatched)]);

    final results = await query.get();
    return results.map((data) => _out(WatchHistory.fromDrift(data))).toList();
  }

  Future<void> deleteWatchHistory(String playlistId, String streamId) async {
    // Trakt ne doit pas remettre ce titre au prochain lancement.
    final before = await getWatchHistory(playlistId, streamId);
    if (before != null && ProfileService.active.value.isMain) TraktService.onRemoved(before);
    await (_database.delete(_database.watchHistories)..where(
          (tbl) =>
              tbl.playlistId.equals(_s(playlistId)) & tbl.streamId.equals(streamId),
        ))
        .go();
  }

  Future<void> deletePlaylistHistory(String playlistId) async {
    final base = ProfileService.baseOf(playlistId);
    await (_database.delete(_database.watchHistories)
          ..where((tbl) => tbl.playlistId.equals(base) | tbl.playlistId.like('$base~%')))
        .go();
  }

  Future<void> clearAllHistory() async {
    await _database.delete(_database.watchHistories).go();
  }
}
