import 'package:another_iptv_player/services/profile_service.dart';
import 'dart:async';

import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/watch_history.dart';
import 'package:another_iptv_player/services/trakt_service.dart';
import 'package:another_iptv_player/services/provider_tmdb_index.dart';
import 'package:another_iptv_player/services/tvmaze_service.dart';
import 'package:another_iptv_player/services/watch_history_service.dart';
import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/data/discovery_catalog.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/omdb_service.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/rating_utils.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:another_iptv_player/utils/limiter.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  static bool _articleClash(String tmdbTitle, String providerName) {
    String? art(String key) {
      final w = key.split(' ').first;
      return (w == 'le' || w == 'la') ? w : null;
    }
    final a = art(TitleNormalizer.normalizeKey(tmdbTitle));
    final b = art(TitleNormalizer.parse(providerName).key);
    return a != null && b != null && a != b;
  }

  /// Autres noms possibles donnés par une saga : "Rocky 5", "Shrek 3",
  /// "L'Âge de glace 5" (le fournisseur numérote souvent les suites).
  static final Map<String, List<String>> _altTitles = {};

  /// Comment chaque film a été reconnu (pour le rapport de diagnostic).
  static final Map<String, String> matchReason = {};

  static Future<ContentItem?> _matchOne(TmdbItem t) async {
    final key = '${t.isTv ? 'tv' : 'movie'}:${t.id}';
    if (_matchCache.containsKey(key)) return _matchCache[key];
    final titles = [
      t.title,
      if (t.originalTitle != null) t.originalTitle!,
      ...?_altTitles[key],
    ];
    ContentItem? item;

    // 1. Identifiant TMDB donné par le fournisseur : correspondance exacte.
    final exactIds = ProviderTmdbIndex.itemsFor(t.id, isTv: t.isTv);
    if (exactIds.isNotEmpty) {
      final exact = [
        for (final id in exactIds)
          if ((t.isTv ? CatalogIndex.seriesById(id) : CatalogIndex.movieById(id)) case final it?) it,
      ];
      if (exact.isNotEmpty) {
        item = ContentGrouping.groupMovies(exact).first;
        if (t.vote > 0) rememberTmdbRating(item, t.vote);
        matchReason[key] = 'identifiant TMDB du fournisseur';
        return _matchCache[key] = item;
      }
    }

    // Un titre dont le fournisseur donne un AUTRE identifiant TMDB n'est
    // jamais pris à la place (plus de fausse couverture).
    bool otherFilm(ContentItem it) {
      final known = ProviderTmdbIndex.tmdbOf(it.id, isTv: t.isTv);
      return known != null && known != t.id;
    }

    if (t.isTv) {
      final all = await CatalogIndex.findSeries(titles);
      final found = <ContentItem>[];
      for (final it in all) {
        if (otherFilm(it)) continue;
        if (await _posterCheck(it, t) != false) found.add(it);
      }
      if (found.isNotEmpty) item = ContentGrouping.groupMovies(found).first;
    } else {
      final candidates = await CatalogIndex.movieCandidates(
        titles,
        year: t.year,
        originalLanguage: t.originalLanguage,
      );
      final found = <ContentItem>[];
      for (final c in candidates) {
        if (otherFilm(c.$1)) continue;
        // "Le Pianiste" n'est pas "La Pianiste" (l'article compte ici).
        if (_articleClash(t.title, c.$1.name)) {
          matchReason['$key|refus|${c.$1.name}'] = 'article différent (le / la)';
          continue;
        }
        // Un nom en arabe n'est jamais pris pour un film non arabe.
        if (t.originalLanguage != 'ar' && _arabicScript.hasMatch(c.$1.name)) {
          matchReason['$key|refus|${c.$1.name}'] = 'nom en arabe';
          continue;
        }
        // La couverture du fournisseur vient de TMDB : on vérifie qu'elle
        // appartient bien à CE film (sinon : mauvais film, fausse couverture).
        final pc = await _posterCheck(c.$1, t);
        if (pc == false) {
          matchReason['$key|refus|${c.$1.name}'] = 'couverture d\'un autre film';
          continue;
        }
        if (pc == true) {
          found.add(c.$1);
          matchReason[key] = 'couverture identique';
          continue;
        }
        // Nom avec la bonne année : sûr. Sans année : petite vérification
        // (évite de confondre deux films du même titre, ex. "L'Odyssée").
        if (c.$2 != null) {
          found.add(c.$1);
          matchReason[key] ??= 'nom + année (score ${c.$3.toStringAsFixed(2)})';
        } else if (await _sameMovie(c.$1, t, c.$3)) {
          found.add(c.$1);
          matchReason[key] ??= 'nom sans année, vérifié (score ${c.$3.toStringAsFixed(2)})';
        } else {
          matchReason['$key|refus|${c.$1.name}'] = 'nom sans année, non confirmé';
        }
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
    await Future.wait([
      CatalogIndex.ensureLoaded(),
      _loadVerified(),
      if (AppState.currentPlaylist != null) ProviderTmdbIndex.ensureLoaded(AppState.currentPlaylist!.id),
    ]);
    final items = await pool(list, 8, _matchOne);
    final out = <DiscoveryEntry>[];
    final seen = <String>{};
    // Deux films TMDB reconnus comme le même film de l'abonnement
    // (ex. "L'Âge de glace" et "L'Âge de glace 2") : on garde celui dont
    // l'année colle le mieux ; l'autre reste affiché comme non disponible.
    final owner = <String, int>{};
    int gap(int i) {
      final it = items[i]!;
      final y = int.tryParse(TitleNormalizer.parse(it.name).year ?? '');
      final ty = int.tryParse(list[i].year ?? '');
      final yearGap = (y == null || ty == null) ? 50 : (y - ty).abs();
      final num = RegExp(r'\b(\d)\b');
      final a = num.firstMatch(TitleNormalizer.parse(it.name).key)?.group(1);
      final b = num.firstMatch(TitleNormalizer.normalizeKey(list[i].title))?.group(1);
      return yearGap + (a == b ? 0 : 20);
    }
    for (var i = 0; i < list.length; i++) {
      final item = items[i];
      if (item == null) continue;
      final k = '${item.contentType.name}|${item.id}';
      final prev = owner[k];
      if (prev == null || gap(i) < gap(prev)) owner[k] = i;
    }
    for (var i = 0; i < list.length; i++) {
      final item = items[i];
      if (item != null && owner['${item.contentType.name}|${item.id}'] == i) {
        if (!seen.add('${item.contentType.name}|${item.id}')) continue;
        out.add(DiscoveryEntry(list[i], item));
      } else if (keepMissing) {
        out.add(DiscoveryEntry(list[i], null));
      }
    }
    return out;
  }

  static final Map<String, bool> _verified = {};

  /// Vérifications auprès du fournisseur : 2 à la fois maximum, pour ne pas
  /// ralentir le chargement des affiches (souvent hébergées chez lui).
  static final Limiter _providerLimiter = Limiter(2);
  static int _providerFailures = 0;
  static DateTime _providerPausedUntil = DateTime(2000);
  static bool _verifiedLoaded = false;
  static Timer? _saveTimer;
  static const _verifiedPref = 'discovery_verified_v1';

  /// Les vérifications auprès du fournisseur sont gardées entre deux
  /// lancements : la 2e ouverture d'une saga est quasi instantanée.
  static Future<void> _loadVerified() async {
    if (_verifiedLoaded) return;
    _verifiedLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final e in prefs.getStringList(_verifiedPref) ?? const <String>[]) {
        final i = e.lastIndexOf('=');
        if (i > 0) _verified[e.substring(0, i)] = e.substring(i + 1) == '1';
      }
    } catch (_) {}
  }

  static void _saveVerifiedSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final list = [for (final e in _verified.entries) '${e.key}=${e.value ? 1 : 0}'];
        await prefs.setStringList(
          _verifiedPref,
          list.length > 4000 ? list.sublist(list.length - 4000) : list,
        );
      } catch (_) {}
    });
  }

  /// Bouton "Actualiser" : on oublie tout (nouveau catalogue).
  static Future<void> clearAll() async {
    _matchCache.clear();
    _verified.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_verifiedPref);
    } catch (_) {}
  }

  /// Le film de l'abonnement (nom sans année) est-il bien ce film TMDB ?
  static final _tmdbFile = RegExp(r'/t/p/[^/]+/([A-Za-z0-9_-]+\.(?:jpg|jpeg|png|webp))', caseSensitive: false);

  /// true : la couverture du fournisseur est une image de ce film.
  /// false : c'est l'image d'un AUTRE film → mauvaise association.
  /// null : on ne peut pas savoir (couverture hébergée ailleurs).
  static Future<bool?> _posterCheck(ContentItem item, TmdbItem t) async {
    final m = _tmdbFile.firstMatch(item.imagePath);
    if (m == null) return null;
    final file = m.group(1)!;
    final poster = t.posterUrl;
    if (poster != null && poster.endsWith('/$file')) return true;
    try {
      final files = await _tmdb.posterFiles(t.id, isTv: t.isTv);
      if (files.isEmpty) return null;
      return files.contains(file);
    } catch (_) {
      return null;
    }
  }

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
      // Serveur du fournisseur qui ne répond plus : on le laisse tranquille
      // 10 minutes (sinon les demandes s'empilent et bloquent l'abonnement).
      if (repo == null || DateTime.now().isBefore(_providerPausedUntil)) {
        return _verified[key] = result;
      }
      // La place dans la file est gardée jusqu'à la vraie fin de la demande
      // (pas seulement jusqu'au délai) : jamais plus de 2 demandes ouvertes.
      Map<String, dynamic>? info;
      try {
        info = await _providerLimiter
            .run(() => repo.getVodInfo(item.id))
            .timeout(const Duration(seconds: 4));
        _providerFailures = 0;
      } catch (_) {
        if (++_providerFailures >= 4) {
          _providerPausedUntil = DateTime.now().add(const Duration(minutes: 10));
          _providerFailures = 0;
        }
        return _verified[key] = result;
      }
      final data = info?['info'] is Map ? info!['info'] as Map : info;
      final tmdbId = int.tryParse('${data?['tmdb_id'] ?? ''}');
      // On retient l'identifiant : la prochaine fois, correspondance exacte.
      if (tmdbId != null && tmdbId > 0) ProviderTmdbIndex.learn(item.id, tmdbId, isTv: false);
      final release = '${data?['releasedate'] ?? data?['release_date'] ?? data?['year'] ?? ''}';
      final y = RegExp(r'(19|20)\d{2}').firstMatch(release)?.group(0);
      if (tmdbId != null && tmdbId > 0 && tmdbId == t.id) {
        result = true;
      } else if (y != null && ty != null) {
        result = (int.parse(y) - ty).abs() <= 1;
      } else if (tmdbId != null && tmdbId > 0) {
        result = false;
      }
      _verified[key] = result;
      if (info != null) _saveVerifiedSoon();
      return result;
    } catch (_) {
      // Serveur lent : on garde la règle "film pas récent" (sans l'enregistrer).
    }
    return _verified[key] = result;
  }

  /// Listes de l'accueil : sans les films / séries en arabe (à ta demande).
  static Future<List<DiscoveryEntry>> _available(Future<List<TmdbItem>> f) async {
    final out = await match((await f).where((t) => !isArabic(t)).toList());
    // Le titre trouvé chez le fournisseur peut aussi être en arabe.
    return out.where((e) => e.item == null || !_arabicScript.hasMatch(e.item!.name)).toList();
  }

  static final _arabicScript = RegExp(r'[\u0600-\u06FF]');

  /// Film / série en arabe (langue d'origine ou titre en écriture arabe).
  static bool isArabic(TmdbItem t) =>
      t.originalLanguage == 'ar' ||
      _arabicScript.hasMatch(t.title) ||
      _arabicScript.hasMatch(t.originalTitle ?? '');

  /// « Dans le même style » pour la page d'un film ou d'une série.
  static Future<List<DiscoveryEntry>> similar(int tmdbId, {required bool isTv}) =>
      _available(_tmdb.recommendations(tmdbId, isTv: isTv));

  /// Pareil, à partir du nom (page série : pas d'identifiant TMDB).
  static Future<List<DiscoveryEntry>> similarByTitle(String title, {required bool isTv, String? year}) async {
    final t = await _tmdb.searchItem(title, isTv: isTv, year: year);
    if (t == null) return const [];
    final list = await similar(t.id, isTv: isTv);
    return list.where((e) => e.tmdb.id != t.id).toList();
  }

  // ---- Accueil -------------------------------------------------------

  static Future<List<DiscoveryEntry>> trendingWeek(bool isTv) => _available(
        _tmdb.fetchList('/trending/${isTv ? 'tv' : 'movie'}/week', pages: 3, isTv: isTv),
      );

  static Future<List<DiscoveryEntry>> trendingDay(bool isTv) => _available(
        _tmdb.fetchList('/trending/${isTv ? 'tv' : 'movie'}/day', pages: 3, isTv: isTv),
      );

  /// Les mieux notés (sans les films en arabe, à ta demande).
  static Future<List<DiscoveryEntry>> topRated(bool isTv) => _available(
        _tmdb
            .fetchList('/${isTv ? 'tv' : 'movie'}/top_rated', pages: 5, isTv: isTv)
            .then((l) => l.where((t) => !isArabic(t)).toList()),
      );

  /// Tous les films d'un personnage (Batman, Spider-Man...).
  static Future<List<DiscoveryEntry>> character(CharacterDef c) async {
    final id = await _tmdb.keywordId(c.keyword);
    final fromTitles = (await pool(c.titles, 6, (String t) => _searchTitle(t, false))).whereType<TmdbItem>().toList();
    if (id == null) {
      fromTitles.sort((a, b) => (a.date ?? '9999').compareTo(b.date ?? '9999'));
      return match(fromTitles, keepMissing: true);
    }
    final list = await _tmdb.fetchList(
      '/discover/movie',
      params: {
        'with_keywords': '$id',
        'sort_by': 'primary_release_date.asc',
        'primary_release_date.lte': DateTime.now().toIso8601String().substring(0, 10),
        'vote_count.gte': '50',
        ..._realMovies,
      },
      pages: 4,
      isTv: false,
    );
    for (final t in fromTitles) {
      if (!list.any((x) => x.id == t.id)) list.add(t);
    }
    list.sort((a, b) => (a.date ?? '9999').compareTo(b.date ?? '9999'));
    return match(list, keepMissing: true);
  }

  static final Map<String, Future<String?>> _characterPhoto = {};

  /// Image ronde du personnage : l'affiche de son film le plus connu.
  static Future<String?> characterPhoto(CharacterDef c) =>
      _characterPhoto[c.name] ??= _searchTitle(c.photoFrom, false).then((t) => t?.posterUrl);

  static Future<List<DiscoveryEntry>> popular(bool isTv) => _available(
        _tmdb.fetchList('/${isTv ? 'tv' : 'movie'}/popular', pages: 5, isTv: isTv),
      );

  /// Prochaines sorties (films) / séries en cours de diffusion — y compris
  /// ce qui n'est pas encore dans l'abonnement.
  static Future<List<DiscoveryEntry>> upcoming(bool isTv) async {
    final now = DateTime.now();
    String d(DateTime x) => x.toIso8601String().substring(0, 10);
    final list = isTv
        ? await _tmdb.fetchList(
            '/discover/tv',
            params: {
              'air_date.gte': d(now.subtract(const Duration(days: 3))),
              'air_date.lte': d(now.add(const Duration(days: 30))),
              'sort_by': 'popularity.desc',
              // Ni infos, ni talk-shows, ni téléréalité, ni feuilletons quotidiens.
              'without_genres': '10763,10764,10767,10766',
              'vote_count.gte': '30',
            },
            pages: 3,
            isTv: true,
          )
        : await _tmdb.fetchList(
            '/movie/upcoming',
            params: {'region': 'FR'},
            pages: 3,
            isTv: false,
          );
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final filtered = (isTv ? list : list.where((t) => (t.date ?? '').compareTo(today) >= 0).toList())
        .where((t) => !isArabic(t))
        .toList();
    if (!isTv) {
      filtered.sort((a, b) => (a.date ?? '').compareTo(b.date ?? ''));
      return match(filtered, keepMissing: true);
    }
    // Séries : celles de ton abonnement d'abord, avec la date du prochain
    // épisode (TVmaze) au lieu de la date de la 1re saison.
    final matched = await match(filtered, keepMissing: true);
    matched.sort((a, b) => (a.available ? 0 : 1).compareTo(b.available ? 0 : 1));
    return pool(matched, 6, (DiscoveryEntry e) async {
      final info = await TvmazeService.show(e.tmdb.title);
      final next = info?.next;
      final prev = info?.previous;
      String fmt(DateTime x) => '${x.day.toString().padLeft(2, '0')}/${x.month.toString().padLeft(2, '0')}';
      final label = next?.airdate != null
          ? '${next!.code} le ${fmt(next.airdate!)}'
          : (info?.hasNewEpisode() ?? false) && prev?.airdate != null
              ? 'Nouveau : ${prev!.code}'
              : 'Nouvelle saison';
      return e.copyWith(label: label);
    });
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

  /// "Titre" ou "Titre|année" (pour les titres ambigus : "Batman|1989").
  static Future<TmdbItem?> _searchTitle(String raw, bool isTv) {
    final i = raw.lastIndexOf('|');
    if (i > 0 && int.tryParse(raw.substring(i + 1)) != null) {
      return _tmdb.searchItem(raw.substring(0, i), isTv: isTv, year: raw.substring(i + 1));
    }
    return _tmdb.searchItem(raw, isTv: isTv);
  }

  /// Ni documentaires (making-of), ni téléfilms, ni courts métrages.
  static const Map<String, String> _realMovies = {
    'without_genres': '99,10770',
    'with_runtime.gte': '70',
  };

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
      // Collections et titres en parallèle.
      final results = await Future.wait([
        _tmdb.collectionByName(saga.collectionQuery!),
        for (final extra in saga.extraCollections) _tmdb.collectionByName(extra),
      ]);
      final extraTitles = pool(saga.titles, 6, (String title) => _searchTitle(title, saga.isTv));
      for (final r in results) {
        for (final t in r) {
          if (!list.any((x) => x.id == t.id)) list.add(t);
        }
      }
      final extra = await extraTitles;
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
          if (!saga.isTv) ..._realMovies,
          if (!saga.isTv) 'vote_count.gte': '100',
        },
        pages: 4,
        isTv: saga.isTv,
      ));
    } else {
      final found = await pool(saga.titles, 6, (String title) => _searchTitle(title, saga.isTv));
      for (final t in found.whereType<TmdbItem>()) {
        if (!list.any((x) => x.id == t.id)) list.add(t);
      }
      if (!saga.isTv) list.sort((a, b) => (a.date ?? '9999').compareTo(b.date ?? '9999'));
    }
    if (!saga.isTv) _addNumberedTitles(list);
    return match(list, keepMissing: true);
  }

  /// Saga dont la plupart des films commencent comme le 1er ("Rocky",
  /// "Shrek", "Jurassic") : le Nième film peut s'appeler "<1er titre> N".
  static void _addNumberedTitles(List<TmdbItem> list) {
    if (list.length < 3 || list.length > 12) return;
    final base = list.first.title;
    final first = CatalogIndex.tokensOf(TitleNormalizer.normalizeKey(base));
    if (first.isEmpty) return;
    final same = list.where((t) {
      final tk = CatalogIndex.tokensOf(TitleNormalizer.normalizeKey(t.title));
      return tk.isNotEmpty && tk.first == first.first;
    }).length;
    if (same * 2 < list.length) return;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    for (var i = 1; i < list.length; i++) {
      final t = list[i];
      if ((t.date ?? '9999').compareTo(today) > 0) continue;
      _altTitles['movie:${t.id}'] = ['$base ${i + 1}'];
    }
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
    } else if (studio.watchProvider != null) {
      // Plateforme : tous les films proposés (ex. Netflix France).
      list = await _tmdb.fetchList(
        '/discover/movie',
        params: {
          'with_watch_providers': '${studio.watchProvider}',
          'watch_region': 'FR',
          'sort_by': 'popularity.desc',
          ..._realMovies,
        },
        pages: 15,
        isTv: false,
      );
    } else {
      final id = studio.companyId ?? (await _tmdb.searchCompany(studio.companyQuery ?? studio.name))?.id;
      if (id == null) return [];
      list = await _tmdb.fetchList(
        '/discover/movie',
        params: {
          'with_companies': '$id',
          'sort_by': 'popularity.desc',
          ..._realMovies,
        },
        pages: 10,
        isTv: false,
      );
    }
    final found = await match(list);
    // Rien dans l'abonnement : on montre quand même les films du studio.
    return found.isNotEmpty ? found : match(list, keepMissing: true);
  }

  static Future<TmdbCompany?> studioInfo(StudioDef studio) {
    if (studio.networkId != null) return _tmdb.getNetwork(studio.networkId!);
    return _tmdb.searchCompany(studio.companyQuery ?? studio.name);
  }

  /// Films primés encore « non disponibles » : on les cherche dans la
  /// catégorie de récompense du fournisseur (ex. « OSCARS »).
  static Future<List<DiscoveryEntry>> _fromProviderCategories(
    List<DiscoveryEntry> entries,
    AwardDef award,
  ) async {
    if (entries.every((e) => e.available)) return entries;
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return entries;
    final n = award.name.toLowerCase();
    final pattern = n.contains('oscar')
        ? RegExp(r'oscar', caseSensitive: false)
        : n.contains('palme')
            ? RegExp(r'palme|cannes', caseSensitive: false)
            : n.contains('globe')
                ? RegExp(r'globe', caseSensitive: false)
                : n.contains('emmy')
                    ? RegExp(r'emmy', caseSensitive: false)
                    : RegExp(r'r[ée]compens|award|prim[ée]', caseSensitive: false);
    final db = getIt<AppDatabase>();
    final cats = await (db.select(db.categories)
          ..where((t) => t.playlistId.equals(playlist.id))
          ..where((t) => t.type.equals(award.isTv ? 'series' : 'vod')))
        .get();
    final ids = {for (final c in cats) if (pattern.hasMatch(c.categoryName)) c.categoryId};
    if (ids.isEmpty) return entries;
    final used = {for (final e in entries) if (e.item != null) e.item!.id};
    final out = <DiscoveryEntry>[];
    for (final e in entries) {
      if (e.available) {
        out.add(e);
        continue;
      }
      final item = await CatalogIndex.bestInCategories(
        ids,
        [e.tmdb.title, if (e.tmdb.originalTitle != null) e.tmdb.originalTitle!],
        isTv: award.isTv,
        year: e.tmdb.year,
      );
      // Même vérification par l'affiche : pas de fausse couverture.
      if (item != null && await _posterCheck(item, e.tmdb) != false && used.add(item.id)) {
        out.add(DiscoveryEntry(e.tmdb, item));
      } else {
        out.add(e);
      }
    }
    return out;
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
    var matched = await match(list, keepMissing: true);
    matched = await _fromProviderCategories(matched, award);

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
  /// Acteurs présents dans plusieurs films / séries de la saga.
  static Future<List<SagaActor>> sagaCast(List<DiscoveryEntry> entries) async {
    final works = entries.map((e) => e.tmdb).take(40).toList();
    if (works.length < 2) return const [];
    final casts = await pool(works, 8, (TmdbItem t) => _tmdb.castOf(t.id, isTv: t.isTv));
    final byId = <int, SagaActor>{};
    for (var i = 0; i < works.length; i++) {
      final seenHere = <int>{};
      for (final c in casts[i]) {
        if (!seenHere.add(c.$1)) continue;
        final a = byId.putIfAbsent(c.$1, () => SagaActor(c.$1, c.$2, c.$3));
        a.count++;
        a.photo ??= c.$3;
        a.orderSum += c.$5;
        if (c.$4 != null && c.$4!.trim().isNotEmpty) {
          a.roles[c.$4!.trim()] = (a.roles[c.$4!.trim()] ?? 0) + 1;
        }
      }
    }
    final list = byId.values.where((a) => a.count >= 2).toList()
      ..sort((a, b) {
        final c = b.count.compareTo(a.count);
        return c != 0 ? c : (a.orderSum / a.count).compareTo(b.orderSum / b.count);
      });
    return list.take(30).toList();
  }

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
      final t = await _searchTitle(saga.titles.first, saga.isTv);
      if (t == null) return (backdrop: null, logo: null);
      return (backdrop: t.backdropUrl, logo: await _tmdb.titleLogo(t.id, isTv: saga.isTv));
    }
    return (backdrop: null, logo: null);
  }

  /// Image du dernier lauréat pour la tuile d'une récompense.
  static final Map<String, Future<String?>> _awardArt = {};

  static final Set<String> _awardArtUsed = {};

  /// Image d'une récompense : un lauréat récent, différent pour chaque
  /// tuile (sinon Emmy et Golden Globes montrent la même série).
  static Future<String?> awardArt(AwardDef award) =>
      _awardArt[award.name + award.subtitle] ??= () {
        if (award.winners.isEmpty) return Future<String?>.value(null);
        final w = award.winners.firstWhere(
          (x) => !_awardArtUsed.contains(x.$1),
          orElse: () => award.winners.first,
        );
        _awardArtUsed.add(w.$1);
        return () async {
          if (!await _tmdb.isConfigured) return null;
          final t = await _tmdb.searchItem(w.$1, isTv: award.isTv, year: award.isTv ? null : '${w.$2}');
          if (t == null) return null;
          return _tmdb.bestBackdrop(t.id, isTv: award.isTv, fallback: t.backdropUrl);
        }();
      }();

  /// Image de fond d'un titre ("Titre|année"), en HD si possible.
  static final Map<String, Future<String?>> _backdropOf = {};
  static Future<String?> backdropOf(String title, {bool isTv = false}) =>
      _backdropOf['$isTv$title'] ??= _searchTitle(title, isTv).then((t) =>
          t == null ? null : _tmdb.bestBackdrop(t.id, isTv: isTv, fallback: t.backdropUrl));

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

/// Trakt : listes et reprise de lecture entre appareils.
class TraktSync {
  TraktSync._();

  static Future<List<DiscoveryEntry>> _toEntries(List<TraktEntry> list, bool isTv) async {
    final items = await DiscoveryService.pool(list, 8, (TraktEntry e) => TmdbService.instance.itemById(e.tmdbId, isTv: isTv));
    return DiscoveryService.match([
      for (final r in items)
        if (r != null && !DiscoveryService.isArabic(r.$1)) r.$1,
    ]);
  }

  static Future<List<DiscoveryEntry>> watchlist(bool isTv) async =>
      _toEntries(await TraktService.watchlist(isTv: isTv), isTv);

  static Future<List<DiscoveryEntry>> recommendations(bool isTv) async =>
      _toEntries(await TraktService.recommendations(isTv: isTv), isTv);

  static bool _pulled = false;

  /// Récupère les films commencés sur un autre appareil (une fois par
  /// lancement) et les ajoute à « Continuer la lecture ».
  static Future<int> pullPlayback({bool force = false}) async {
    if (_pulled && !force) return 0;
    _pulled = true;
    final playlist = AppState.currentPlaylist;
    if (playlist == null || !await TraktService.isConnected) return 0;
    // Trakt = le compte de l'appareil : seulement pour le profil principal.
    if (!ProfileService.active.value.isMain) return 0;
    final service = WatchHistoryService();
    final dismissed = await TraktService.dismissed();
    bool wasDismissed(String streamId, DateTime? pausedAt) {
      final t = dismissed[streamId];
      if (t == null) return false;
      // Retiré à la main : on ne le remet que s'il a été relancé après.
      return pausedAt == null || pausedAt.millisecondsSinceEpoch <= t;
    }
    var count = 0;
    for (final e in await TraktService.playback()) {
      try {
        final r = await TmdbService.instance.itemById(e.tmdbId, isTv: false);
        if (r == null) continue;
        final found = await DiscoveryService.match([r.$1]);
        if (found.isEmpty || found.first.item == null) continue;
        final item = found.first.item!;
        if (wasDismissed(item.id, e.pausedAt) || wasDismissed('movie:${e.tmdbId}', e.pausedAt)) continue;
        final local = await service.getWatchHistory(playlist.id, item.id);
        if (local != null && e.pausedAt != null && !local.lastWatched.isBefore(e.pausedAt!)) continue;
        final total = local?.totalDuration ?? Duration(minutes: r.$2 ?? 120);
        final watched = Duration(milliseconds: (total.inMilliseconds * (e.progress ?? 0) / 100).round());
        TraktService.suppressPush = true;
        try {
          await service.saveWatchHistory(WatchHistory(
            playlistId: playlist.id,
            contentType: ContentType.vod,
            streamId: item.id,
            watchDuration: watched,
            totalDuration: total,
            lastWatched: e.pausedAt ?? DateTime.now(),
            imagePath: item.imagePath,
            title: item.name,
          ));
        } finally {
          TraktService.suppressPush = false;
        }
        count++;
      } catch (_) {}
    }

    // Épisodes de séries commencés ailleurs.
    final db = getIt<AppDatabase>();
    for (final e in await TraktService.episodePlayback()) {
      try {
        final r = await TmdbService.instance.itemById(e.$1, isTv: true);
        if (r == null) continue;
        final found = await DiscoveryService.match([r.$1]);
        if (found.isEmpty || found.first.item == null) continue;
        final series = found.first.item!;
        final eps = await db.getEpisodesBySeason(series.id, e.$2, playlist.id);
        final ep = eps.where((x) => x.episodeNum == e.$3).firstOrNullSafe;
        if (ep == null) continue; // série jamais ouverte sur cet appareil
        if (wasDismissed(ep.episodeId, e.$5) || wasDismissed('ep:${e.$1}:${e.$2}:${e.$3}', e.$5)) continue;
        final local = await service.getWatchHistory(playlist.id, ep.episodeId);
        if (local != null && e.$5 != null && !local.lastWatched.isBefore(e.$5!)) continue;
        final total = local?.totalDuration ?? const Duration(minutes: 45);
        TraktService.suppressPush = true;
        try {
          await service.saveWatchHistory(WatchHistory(
            playlistId: playlist.id,
            contentType: ContentType.series,
            streamId: ep.episodeId,
            seriesId: series.id,
            watchDuration: Duration(milliseconds: (total.inMilliseconds * e.$4 / 100).round()),
            totalDuration: total,
            lastWatched: e.$5 ?? DateTime.now(),
            imagePath: series.imagePath,
            title: ep.title,
          ));
        } finally {
          TraktService.suppressPush = false;
        }
        count++;
      } catch (_) {}
    }
    return count;
  }
}

/// Acteur récurrent d'une saga.
class SagaActor {
  final int id;
  final String name;
  String? photo;
  int count = 0;
  int orderSum = 0;
  final Map<String, int> roles = {};
  SagaActor(this.id, this.name, this.photo);

  /// Rôle le plus fréquent (ex. "Harry Potter").
  String? get role {
    if (roles.isEmpty) return null;
    return (roles.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }
}
