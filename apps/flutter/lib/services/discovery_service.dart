import 'package:another_iptv_player/data/discovery_catalog.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';

/// Un film / une série TMDB, avec sa version dans l'abonnement si elle existe.
class DiscoveryEntry {
  final TmdbItem tmdb;
  final ContentItem? item;
  const DiscoveryEntry(this.tmdb, this.item);
  bool get available => item != null;
}

/// Croise les listes TMDB (tendances, sagas, studios...) avec le catalogue
/// de l'abonnement.
class DiscoveryService {
  DiscoveryService._();

  static TmdbService get _tmdb => TmdbService.instance;

  /// Associe chaque élément TMDB au contenu de l'abonnement.
  /// [keepMissing] : garder aussi ce qui n'est pas dans l'abonnement.
  static Future<List<DiscoveryEntry>> match(
    List<TmdbItem> list, {
    bool keepMissing = false,
  }) async {
    await CatalogIndex.ensureLoaded();
    final out = <DiscoveryEntry>[];
    final seen = <String>{};
    for (final t in list) {
      final titles = [t.title, if (t.originalTitle != null) t.originalTitle!];
      ContentItem? item;
      if (t.isTv) {
        final found = await CatalogIndex.findSeries(titles);
        if (found.isNotEmpty) item = ContentGrouping.groupMovies(found).first;
      } else {
        final found = await CatalogIndex.findMovies(titles, year: t.year);
        if (found.isNotEmpty) item = ContentGrouping.groupMovies(found).first;
      }
      if (item != null) {
        if (!seen.add('${item.contentType.name}|${item.id}')) continue;
        out.add(DiscoveryEntry(t, item));
      } else if (keepMissing) {
        out.add(DiscoveryEntry(t, null));
      }
    }
    return out;
  }

  static Future<List<DiscoveryEntry>> _available(Future<List<TmdbItem>> f) async =>
      match(await f);

  // ---- Accueil -------------------------------------------------------

  static Future<List<DiscoveryEntry>> trendingWeek(bool isTv) => _available(
        _tmdb.fetchList('/trending/${isTv ? 'tv' : 'movie'}/week', pages: 5, isTv: isTv),
      );

  static Future<List<DiscoveryEntry>> trendingDay(bool isTv) => _available(
        _tmdb.fetchList('/trending/${isTv ? 'tv' : 'movie'}/day', pages: 3, isTv: isTv),
      );

  static Future<List<DiscoveryEntry>> topRated(bool isTv) => _available(
        _tmdb.fetchList('/${isTv ? 'tv' : 'movie'}/top_rated', pages: 10, isTv: isTv),
      );

  static Future<List<DiscoveryEntry>> popular(bool isTv) => _available(
        _tmdb.fetchList('/${isTv ? 'tv' : 'movie'}/popular', pages: 5, isTv: isTv),
      );

  /// Prochaines sorties (films) / séries en cours de diffusion — y compris
  /// ce qui n'est pas encore dans l'abonnement.
  static Future<List<DiscoveryEntry>> upcoming(bool isTv) async {
    final list = isTv
        ? await _tmdb.fetchList('/tv/on_the_air', pages: 2, isTv: true)
        : await _tmdb.fetchList(
            '/movie/upcoming',
            params: {'region': 'FR'},
            pages: 3,
            isTv: false,
          );
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final filtered = isTv
        ? list
        : list.where((t) => (t.date ?? '').compareTo(today) >= 0).toList();
    filtered.sort((a, b) => (a.date ?? '').compareTo(b.date ?? ''));
    return match(filtered, keepMissing: true);
  }

  // ---- Sagas, studios, récompenses ----------------------------------

  static Future<List<DiscoveryEntry>> saga(SagaDef saga) async {
    List<TmdbItem> list;
    if (saga.collectionQuery != null) {
      list = await _tmdb.collectionByName(saga.collectionQuery!);
    } else if (saga.companyQuery != null) {
      final company = await _tmdb.searchCompany(saga.companyQuery!);
      if (company == null) return [];
      list = await _tmdb.fetchList(
        '/discover/${saga.isTv ? 'tv' : 'movie'}',
        params: {
          'with_companies': '${company.id}',
          'sort_by': saga.isTv ? 'first_air_date.asc' : 'primary_release_date.asc',
          if (!saga.isTv) 'primary_release_date.lte': DateTime.now().toIso8601String().substring(0, 10),
        },
        pages: 4,
        isTv: saga.isTv,
      );
    } else {
      list = [];
      for (final title in saga.titles) {
        final t = await _tmdb.searchItem(title, isTv: saga.isTv);
        if (t != null) list.add(t);
      }
    }
    return match(list, keepMissing: true);
  }

  static Future<List<DiscoveryEntry>> studio(StudioDef studio) async {
    List<TmdbItem> list;
    if (studio.networkId != null) {
      list = await _tmdb.fetchList(
        '/discover/tv',
        params: {
          'with_networks': '${studio.networkId}',
          'sort_by': 'popularity.desc',
        },
        pages: 10,
        isTv: true,
      );
    } else {
      final company = await _tmdb.searchCompany(studio.companyQuery ?? studio.name);
      if (company == null) return [];
      list = await _tmdb.fetchList(
        '/discover/movie',
        params: {
          'with_companies': '${company.id}',
          'sort_by': 'popularity.desc',
        },
        pages: 10,
        isTv: false,
      );
    }
    return match(list);
  }

  static Future<TmdbCompany?> studioInfo(StudioDef studio) {
    if (studio.networkId != null) return _tmdb.getNetwork(studio.networkId!);
    return _tmdb.searchCompany(studio.companyQuery ?? studio.name);
  }

  static Future<List<DiscoveryEntry>> award(AwardDef award) async {
    final list = <TmdbItem>[];
    for (final w in award.winners) {
      final t = await _tmdb.searchItem(w.$1, isTv: award.isTv, year: award.isTv ? null : '${w.$2}');
      if (t != null) list.add(t);
    }
    return match(list, keepMissing: true);
  }

  /// Films de la même saga qu'un film donné.
  static Future<List<DiscoveryEntry>> collection(int collectionId) async =>
      match(await _tmdb.collectionParts(collectionId), keepMissing: true);
}
