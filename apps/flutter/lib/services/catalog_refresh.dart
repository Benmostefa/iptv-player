import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/sync_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tâches automatiques au lancement (catalogue du fournisseur, puis
/// synchronisation des favoris), affichées dans une fine barre en haut.
class BackgroundTasks {
  BackgroundTasks._();

  static const _kLast = 'catalog_refresh_last_v1';

  /// Pas plus d'une mise à jour du catalogue toutes les 3 heures.
  static const _minGap = Duration(hours: 3);

  /// (texte, progression 0..1 ou null si indéterminée) ; null = rien en cours.
  static final ValueNotifier<(String, double?)?> status = ValueNotifier(null);

  /// Appelé quand le catalogue a changé (les pages se rechargent).
  static VoidCallback? onCatalogUpdated;

  static bool _started = false;

  /// Au lancement : catalogue (si la dernière mise à jour date) puis favoris.
  static Future<void> runAtStartup() async {
    if (_started) return;
    _started = true;
    await Future.delayed(const Duration(seconds: 3));
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = DateTime.tryParse(prefs.getString(_kLast) ?? '');
      if (last == null || DateTime.now().difference(last) > _minGap) {
        await refreshCatalog();
      }
    } catch (_) {}
    await syncFavorites();
    status.value = null;
  }

  /// Recharge films, séries et chaînes depuis le fournisseur, sans bloquer.
  static Future<bool> refreshCatalog() async {
    final repo = AppState.xtreamCodeRepository;
    if (repo == null) return false;
    var ok = true;
    Future<void> step(String label, double p, Future<Object?> Function() run) async {
      status.value = ('Mise à jour du catalogue : $label', p);
      try {
        if (await run() == null) ok = false;
      } catch (_) {
        ok = false;
      }
    }

    await step('catégories', 0.05, () => repo.getAllCategories(forceRefresh: true));
    await step('chaînes', 0.25, () => repo.getLiveChannelsFromApi(forceRefresh: true));
    await step('films', 0.5, () => repo.getMoviesFromApi(forceRefresh: true));
    await step('séries', 0.8, () => repo.getSeriesFromApi(forceRefresh: true));
    status.value = (ok ? 'Catalogue à jour' : 'Catalogue : mise à jour partielle', 1.0);
    if (ok) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLast, DateTime.now().toIso8601String());
    }
    CatalogIndex.invalidate();
    onCatalogUpdated?.call();
    await Future.delayed(const Duration(seconds: 2));
    return ok;
  }

  /// Synchronise les favoris avec l'appareil associé (téléphone ↔ PC / télé).
  static Future<void> syncFavorites() async {
    final saved = await SyncService.savedDevice();
    if (saved == null) return;
    status.value = ('Synchronisation des favoris avec ${saved.$1.name}…', null);
    final msg = await SyncService.syncWith(saved.$1, saved.$2);
    // Appareil éteint ou absent : on n'insiste pas, sans message.
    if (msg.startsWith('Synchronisé')) {
      status.value = (msg, 1.0);
      await Future.delayed(const Duration(seconds: 3));
    }
  }
}
