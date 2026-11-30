import 'package:another_iptv_player/data/discovery_catalog.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/omdb_service.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/rating_utils.dart';

/// Un film / une série TMDB, avec sa version dans l'abonnement si elle existe.
class DiscoveryEntry {
  final TmdbItem tmdb;
  final ContentItem? item;

  /// Étiquette affichée sous l'affiche (ex. "Emmy 2018, 2019").
  final String? label;

  /// Année servant au tri (ex. année de la dernière récompense).
  final int? sortYear;

  /// Nombre d'Emmys / d'Oscars gagnés (via IMDb/OMDb), si connu.
  final int? wins;

  const DiscoveryEntry(this.tmdb, this.item, {this.label, this.sortYear, this.wins});
  bool get available => item != null;

  DiscoveryEntry copyWith({String? label, int? sortYear, int? wins}) => DiscoveryEntry(
        tmdb,
        item,
        label: label ?? this.label,
        sortYear: sortYear ?? this.sortYear,
        wins: wins ?? this.wins,
      );
}

/// Croise les listes TMDB (tendances, sagas, studios...) avec le catalogue
/// de l'abonnement.
class DiscoveryService {
  DiscoveryService._();

  static TmdbService get _tmdb => TmdbService.instance;

  /// Associe chaque élément TMDB au contenu de l'abonnement.
  /// [keepMissing] : garder aussi ce qui n'est pas dans l'abonnement.
  /// Exécute [fn] sur chaque élément, [n] à la fois (beaucoup plus rapide
  /// que l'un après l'autre).
  static Future<List<R>> pool<T, R>(List<T> items, int n, Future<R> Function(T) fn) async {
    final results = List<R?>.filled(items.length, null);
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final i = next++;
        if (i >= items.length) return;
        results[i] = await fn(items[i]);
      }
    }

    await Future.wait([for (var w = 0; w < n; w++) worker()]);
    return results.cast<R>();
  }

  /// Résultats déjà trouvés pendant la session (clé : film / série TMDB).
  static final Map<String, ContentItem?> _matchCache = {};

  static void clearCache() => _matchCache.clear();

  static Future<ContentItem?> _matchOne(TmdbItem t) async {
    final key = '${t.isTv ? 'tv' : 'movie'}:${t.id}';
    if (_matchCache.containsKey(key)) return _matchCache[key];
    final titles = [t.title, if (t.originalTitle != null) t.originalTitle!];
    ContentItem? item;
    if (t.isTv) {
      final found = await CatalogIndex.findSeries(titles);
      if (found.isNotEmpty) item = ContentGrouping.groupMovies(found).first;
    } else {
      final candidates = await CatalogIndex.movieCandidates(
        titles,
        year: t.year,
        originalLanguage: t.originalLanguage,
      );
      final found = <ContentItem>[];
      for (final c in candidates) {
        // Nom avec la bonne année : sûr. Sans année : petite vérification
        // (évite de confondre deux films du même titre, ex. "L'Odyssée").
        if (c.$2 != null || await _sameMovie(c.$1, t, c.$3)) found.add(c.$1);
      }
      if (found.isNotEmpty) item = ContentGrouping.groupMovies(found).first;
    }
    if (item != null && t.vote > 0) rememberTmdbRating(item, t.vote);
    _matchCache[key] = item;
    return item;
  }

  /// Associe chaque élément TMDB au contenu de l'abonnement.
  /// [keepMissing] : garder aussi ce qui n'est pas dans l'abonnement.
  static Future<List<DiscoveryEntry>> match(
    List<TmdbItem> list, {
    bool keepMissing = false,
  }) async {
    await CatalogIndex.ensureLoaded();
    final items = await pool(list, 8, _matchOne);
    final out = <DiscoveryEntry>[];
    final seen = <String>{};
    for (var i = 0; i < list.length; i++) {
      final item = items[i];
      if (item != null) {
        if (!seen.add('${item.contentType.name}|${item.id}')) continue;
        out.add(DiscoveryEntry(list[i], item));
      } else if (keepMissing) {
        out.add(DiscoveryEntry(list[i], null));
      }
    }
    return out;
  }

  static final Map<String, bool> _verified = {};

  /// Le film de l'abonnement (nom sans année) est-il bien ce film TMDB ?
  static Future<bool> _sameMovie(ContentItem item, TmdbItem t, double score) async {
    final key = '${item.id}|${t.id}';
    final cached = _verified[key];
    if (cached != null) return cached;

    // 1. Même affiche TMDB → c'est le même film.
    final icon = item.imagePath;
    final poster = t.posterUrl;
    if (poster != null && icon.contains('/t/p/') && icon.split('/').last == poster.split('/').last) {
      return _verified[key] = true;
    }

    // 2. Film qui n'est pas récent + titre très ressemblant : on accepte tout
    //    de suite (les homonymes posent surtout problème pour les nouveautés).
    final ty = int.tryParse(t.year ?? '');
    final old = ty != null && ty < DateTime.now().year - 2;
    if (old && score >= 0.8) return _verified[key] = true;

    // 3. Sinon : fiche du fournisseur (identifiant TMDB ou année), avec un
    //    délai maximum pour ne pas bloquer l'affichage.
    var result = old;
    try {
      final repo = AppState.xtreamCodeRepository;
      final info = repo == null
          ? null
          : await repo.getVodInfo(item.id).timeout(const Duration(seconds: 5));
      final data = info?['info'] is Map ? info!['info'] as Map : info;
      final tmdbId = int.tryParse('${data?['tmdb_id'] ?? ''}');
      final release = '${data?['releasedate'] ?? data?['release_date'] ?? data?['year'] ?? ''}';
      final y = RegExp(r'(19|20)\d{2}').firstMatch(release)?.group(0);
      if (tmdbId != null && tmdbId > 0 && tmdbId == t.id) {
        result = true;
      } else if (y != null && ty != null) {
        result = (int.parse(y) - ty).abs() <= 1;
      } else if (tmdbId != null && tmdbId > 0) {
        result = false;
      }
    } catch (_) {
      // Serveur lent : on garde la règle "film pas récent".
    }
    return _verified[key] = result;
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

  /// Films / séries pour enfants (famille) ou d'animation, disponibles.
  static Future<List<ContentItem>> genre({required bool isTv, required bool kids}) async {
    if (!await _tmdb.isConfigured) return [];
    final genres = isTv ? (kids ? '10762' : '16') : (kids ? '10751' : '16');
    final list = await _tmdb.fetchList(
      '/discover/${isTv ? 'tv' : 'movie'}',
      params: {
        'with_genres': genres,
        'sort_by': 'popularity.desc',
        // Pour enfants : sans horreur ni thriller.
        if (kids) 'without_genres': '27,53',
      },
      pages: 15,
      isTv: isTv,
    );
    final matched = await match(list);
    return matched.map((e) => e.item!).toList();
  }

  // ---- Sagas, studios, récompenses ----------------------------------

  static Future<List<DiscoveryEntry>> saga(
    SagaDef saga, {
    bool chronological = false,
  }) async {
    final list = <TmdbItem>[];
    if (chronological && saga.chronology.isNotEmpty) {
      final found = await pool(
        saga.chronology,
        6,
        ((String, int) c) => _tmdb.searchItem(c.$1, isTv: saga.isTv, year: '${c.$2}'),
      );
      list.addAll(found.whereType<TmdbItem>());
      return match(list, keepMissing: true);
    }
    if (saga.collectionQuery != null) {
      list.addAll(await _tmdb.collectionByName(saga.collectionQuery!));
      for (final extra in saga.extraCollections) {
        list.addAll(await _tmdb.collectionByName(extra));
      }
      final extra = await pool(saga.titles, 6, (String title) => _tmdb.searchItem(title, isTv: saga.isTv));
      for (final t in extra.whereType<TmdbItem>()) {
        if (!list.any((x) => x.id == t.id)) list.add(t);
      }
      list.sort((a, b) => (a.date ?? '9999').compareTo(b.date ?? '9999'));
    } else if (saga.companyQuery != null) {
      final company = await _tmdb.searchCompany(saga.companyQuery!);
      if (company == null) return [];
      list.addAll(await _tmdb.fetchList(
        '/discover/${saga.isTv ? 'tv' : 'movie'}',
        params: {
          'with_companies': '${company.id}',
          'sort_by': saga.isTv ? 'first_air_date.asc' : 'primary_release_date.asc',
          if (!saga.isTv) 'primary_release_date.lte': DateTime.now().toIso8601String().substring(0, 10),
        },
        pages: 4,
        isTv: saga.isTv,
      ));
    } else {
      final found = await pool(saga.titles, 6, (String title) => _tmdb.searchItem(title, isTv: saga.isTv));
      list.addAll(found.whereType<TmdbItem>());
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
    // Une série peut gagner plusieurs années : on regroupe les années.
    final years = <String, List<int>>{};
    final order = <String>[];
    final releaseYear = <String, int>{};
    for (final w in award.winners) {
      final ceremony = w.$2 + award.awardYearOffset;
      if (!years.containsKey(w.$1)) {
        order.add(w.$1);
        releaseYear[w.$1] = w.$2;
      }
      years.putIfAbsent(w.$1, () => []).add(ceremony);
    }

    final list = <TmdbItem>[];
    final yearsById = <int, List<int>>{};
    final found = await pool(
      order,
      6,
      (String title) => _tmdb.searchItem(
        title,
        isTv: award.isTv,
        year: award.isTv ? null : '${releaseYear[title]}',
      ),
    );
    for (var i = 0; i < order.length; i++) {
      final t = found[i];
      if (t != null) {
        list.add(t);
        yearsById[t.id] = years[order[i]]!..sort();
      }
    }
    final matched = await match(list, keepMissing: true);

    final omdb = await OmdbService.instance.getApiKey() != null;
    return pool(matched, 6, (DiscoveryEntry e) async {
      final ys = yearsById[e.tmdb.id] ?? const <int>[];
      int? wins;
      if (omdb) {
        final imdb = await _tmdb.imdbIdOf(e.tmdb.id, isTv: award.isTv);
        wins = await OmdbService.instance.wins(imdb, isTv: award.isTv);
      }
      return e.copyWith(
        label: ys.isEmpty ? null : '${award.shortName} ${ys.join(', ')}',
        sortYear: ys.isEmpty ? null : ys.last,
        wins: wins,
      );
    });
  }


  /// Image + logo pour la tuile d'une saga.
  static final Map<String, Future<({String? backdrop, String? logo})>> _sagaArt = {};

  static Future<({String? backdrop, String? logo})> sagaArt(SagaDef saga) =>
      _sagaArt[saga.name + saga.isTv.toString()] ??= _loadSagaArt(saga);

  static Future<({String? backdrop, String? logo})> _loadSagaArt(SagaDef saga) async {
    if (!await _tmdb.isConfigured) return (backdrop: null, logo: null);
    if (saga.collectionQuery != null) {
      final art = await _tmdb.collectionArt(saga.collectionQuery!);
      final logo = art.firstId == null ? null : await _tmdb.titleLogo(art.firstId!, isTv: false);
      return (backdrop: art.backdrop, logo: logo);
    }
    if (saga.companyQuery != null) {
      final company = await _tmdb.searchCompany(saga.companyQuery!);
      if (company == null) return (backdrop: null, logo: null);
      final list = await _tmdb.fetchList(
        '/discover/${saga.isTv ? 'tv' : 'movie'}',
        params: {'with_companies': '${company.id}', 'sort_by': 'popularity.desc'},
        isTv: saga.isTv,
      );
      return (
        backdrop: list.where((t) => t.backdropUrl != null).firstOrNullSafe?.backdropUrl,
        logo: company.logoUrl,
      );
    }
    if (saga.titles.isNotEmpty) {
      final t = await _tmdb.searchItem(saga.titles.first, isTv: saga.isTv);
      if (t == null) return (backdrop: null, logo: null);
      return (backdrop: t.backdropUrl, logo: await _tmdb.titleLogo(t.id, isTv: saga.isTv));
    }
    return (backdrop: null, logo: null);
  }

  /// Image du dernier lauréat pour la tuile d'une récompense.
  static final Map<String, Future<String?>> _awardArt = {};

  static Future<String?> awardArt(AwardDef award) =>
      _awardArt[award.name + award.subtitle] ??= () async {
        if (!await _tmdb.isConfigured || award.winners.isEmpty) return null;
        final w = award.winners.first;
        final t = await _tmdb.searchItem(w.$1, isTv: award.isTv, year: award.isTv ? null : '${w.$2}');
        return t?.backdropUrl;
      }();

  /// Films de la même saga qu'un film donné.
  static Future<List<DiscoveryEntry>> collection(int collectionId) async =>
      match(await _tmdb.collectionParts(collectionId), keepMissing: true);
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNullSafe {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
