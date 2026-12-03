import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/models/series.dart';
import 'package:another_iptv_player/models/vod_streams.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/get_playlist_type.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:flutter/foundation.dart';

class _Entry<T> {
  final T item;
  final String? year;
  final String key;

  /// Morceaux du nom séparés par " - ", ":", "|" ou des parenthèses
  /// ("James Bond 007 - Goldfinger", "Les Infiltrés (The Departed)").
  final List<String> parts;

  /// Morceaux sûrs d'un nom bilingue, coupé à l'année ou à la qualité :
  /// "Démineurs HD The Hurt Locker" → "demineurs", "hurt locker".
  final List<String> strong;
  _Entry(this.item, this.year, this.key, [this.parts = const [], this.strong = const []]);

  List<String>? _tokens;
  List<String> get tokens => _tokens ??= CatalogIndex.tokensOf(key);

  List<List<String>>? _segments;

  /// Noms bilingues "Titre FR Titre EN" coupés en deux morceaux.
  List<List<String>> get segments => _segments ??= [
        ...CatalogIndex.segmentsOf(tokens),
        // Seulement si l'année est connue : elle évite qu'un morceau trop
        // général ("Star Wars") soit pris pour un autre film.
        if (year != null)
          for (final p in parts)
            if (CatalogIndex.tokensOf(p).isNotEmpty) CatalogIndex.tokensOf(p),
        for (final p in strong)
          if (CatalogIndex.tokensOf(p).isNotEmpty) CatalogIndex.tokensOf(p),
      ];
}

/// Index en mémoire de tout le catalogue films / séries de la playlist
/// courante, par titre normalisé. Sert à retrouver toutes les versions d'un
/// film, les favoris d'un ancien abonnement et les films d'un acteur.
class CatalogIndex {
  CatalogIndex._();

  static String? _playlistId;
  static Map<String, List<_Entry<VodStream>>> _movies = {};
  static Map<String, List<_Entry<SeriesStream>>> _series = {};
  static Map<int, List<_Entry<VodStream>>> _moviesByYear = {};
  static Map<String, List<_Entry<VodStream>>> _moviesByFirst = {};
  static Map<String, List<_Entry<SeriesStream>>> _seriesByFirst = {};
  static Map<String, VodStream> _movieById = {};
  static Map<String, List<_Entry<VodStream>>> _moviesByGroup = {};
  static Map<String, SeriesStream> _seriesById = {};

  /// Film / série de l'abonnement par son identifiant chez le fournisseur.
  static ContentItem? movieById(String id) {
    final m = _movieById[id];
    return m == null ? null : movieToItem(m);
  }

  static ContentItem? seriesById(String id) {
    final s = _seriesById[id];
    return s == null ? null : seriesToItem(s);
  }

  /// Coupe "harry potter 1 ecole sorciers harry potter philosophers stone"
  /// en ["harry potter 1 ecole sorciers", "harry potter philosophers stone"].
  static List<List<String>> segmentsOf(List<String> tokens) {
    final out = <List<String>>[tokens];
    if (tokens.length >= 4) {
      final first = tokens.first;
      final parts = <List<String>>[];
      var current = <String>[];
      for (var i = 0; i < tokens.length; i++) {
        if (i > 0 && tokens[i] == first && current.length >= 2) {
          parts.add(current);
          current = <String>[];
        }
        current.add(tokens[i]);
      }
      parts.add(current);
      if (parts.length > 1) out.addAll(parts);
    }
    // Numéro de collection ajouté par le fournisseur devant le titre :
    // "X-Men 8 Deadpool 1" → aussi "Deadpool 1", "Marvel 12 Thor" → "Thor".
    for (var i = 1; i <= 3 && i < tokens.length - 1; i++) {
      if (_number.hasMatch(tokens[i])) {
        final rest = tokens.sublist(i + 1);
        if (!_number.hasMatch(rest.first)) out.add(rest);
        break;
      }
    }
    return out;
  }

  static final _number = RegExp(r'^\d{1,2}$');

  /// Meilleure ressemblance entre un titre cherché et un nom du catalogue
  /// (en testant chaque morceau d'un nom bilingue).
  static double bestScore(List<String> target, List<List<String>> segments) {
    final targetHasNumber = target.any(_number.hasMatch);
    var best = 0.0;
    for (var seg in segments) {
      final orig = seg;
      // "Harry Potter 1 à l'école des sorciers" : le numéro ajouté par le
      // fournisseur ne compte pas (seulement pour les titres assez longs).
      if (!targetHasNumber) {
        final words = seg.where((t) => !_number.hasMatch(t)).toList();
        if (words.length >= 3) {
          seg = words;
        } else if (seg.length >= 2 && seg.last == '1') {
          // "Deadpool 1" = "Deadpool".
          seg = seg.sublist(0, seg.length - 1);
        }
      }
      var sc = similarity(target, seg);
      if (sc < 0.7) {
        final c = _containment(target, orig);
        if (c > sc) sc = c;
      }
      if (sc > best) best = sc;
    }
    return best;
  }

  /// Titre entièrement contenu dans le nom du fournisseur, qui y a ajouté le
  /// titre original ou un acteur ("Forrest Gump Tom Hanks"), ou l'inverse
  /// ("L'Âge de glace 3" dans "L'Âge de glace 3 : Le Temps des dinosaures").
  /// Score volontairement < 0.8 : ces noms sont toujours vérifiés ensuite.
  static double _containment(List<String> target, List<String> seg) {
    if (target.length < 2 || seg.isEmpty || seg.first != target.first) return 0;
    final s = seg.toSet();
    final t = target.toSet();
    if (t.every(s.contains)) {
      // Un numéro en plus ("Iron Man 2") = une suite, pas le même film.
      final extra = s.where((x) => _number.hasMatch(x) && !t.contains(x) && x != '1');
      if (extra.isNotEmpty && t.length < 4) return 0;
      return 0.7 + 0.09 * similarity(target, seg);
    }
    if (seg.length >= 3 && s.any(_number.hasMatch) && s.every(t.contains)) {
      return 0.7 + 0.09 * similarity(target, seg);
    }
    return 0;
  }

  // ---- Comparaison souple des titres -------------------------------
  // "Transformers 2 : La Revanche" ≈ "Transformers : La Revanche",
  // "Da Vinci Code" ≈ "The Da Vinci Code", "Rocky II" ≈ "Rocky 2".
  static const _stopWords = {
    'le', 'la', 'les', 'l', 'un', 'une', 'des', 'de', 'du', 'd', 'et',
    'the', 'a', 'an', 'of', 'and', 'au', 'aux', 'en',
  };
  static const _roman = {'ii': '2', 'iii': '3', 'iv': '4', 'vi': '6', 'vii': '7', 'viii': '8'};

  static const _ordinals = {
    'deuxieme': '2', 'troisieme': '3', 'quatrieme': '4', 'cinquieme': '5', 'sixieme': '6',
    '2eme': '2', '3eme': '3', '4eme': '4', '5eme': '5', '2e': '2', '3e': '3',
  };

  static List<String> tokensOf(String key) {
    final out = key
        .split(' ')
        .where((t) => t.isNotEmpty && !_stopWords.contains(t))
        .map((t) => _roman[t] ?? _ordinals[t] ?? t)
        .toList();
    // "Spectre - 007 Spectre" : "007" et les mots répétés ne comptent pas.
    if (out.length > 1) out.removeWhere((t) => t == '007');
        // "Rocky V" = "Rocky 5" (seulement en dernier mot : "Batman v Superman").
    if (out.length >= 2 && out.last == 'v') out[out.length - 1] = '5';
    return out;
  }

  /// Ressemblance 0..1 entre deux titres (le premier mot doit être le même).
  static double similarity(List<String> a, List<String> b) {
    if (a.isEmpty || b.isEmpty || a.first != b.first) return 0;
    final sa = a.toSet();
    final sb = b.toSet();
    final inter = sa.intersection(sb).length;
    return inter / sa.union(sb).length;
  }
  static Future<void>? _loading;

  static void invalidate() {
    _playlistId = null;
    _movies = {};
    _series = {};
    _moviesByYear = {};
    _moviesByFirst = {};
    _seriesByFirst = {};
    _loading = null;
  }

  static Future<void> ensureLoaded() {
    final playlist = AppState.currentPlaylist;
    if (playlist == null || !isXtreamCode) return Future.value();
    if (_playlistId == playlist.id && _loading != null) return _loading!;
    _playlistId = playlist.id;
    _loading = _load(playlist.id);
    return _loading!;
  }

  static Future<void> _load(String playlistId) async {
    try {
      final db = getIt<AppDatabase>();
      final movies = await db.getVodStreamsByPlaylistId(playlistId);
      final series = await db.getSeriesStreamsByPlaylistId(playlistId);

      // L'analyse des titres se fait hors du thread de l'interface.
      final movieKeys = await compute(_parseAll, movies.map((m) => m.name).toList());
      final seriesKeys = await compute(_parseAll, series.map((s) => s.name).toList());

      final movieMap = <String, List<_Entry<VodStream>>>{};
      final byGroup = <String, List<_Entry<VodStream>>>{};
      for (var i = 0; i < movies.length; i++) {
        final k = movieKeys[i];
        if (k[4] != k[0]) {
          byGroup.putIfAbsent(k[4], () => []).add(_Entry(movies[i], k[1].isEmpty ? null : k[1], k[0]));
        }
        movieMap.putIfAbsent(k[0], () => []).add(_Entry(movies[i], k[1].isEmpty ? null : k[1], k[0], k[2].isEmpty ? const [] : k[2].split('\n'), k[3].isEmpty ? const [] : k[3].split('\n')));
      }
      final seriesMap = <String, List<_Entry<SeriesStream>>>{};
      for (var i = 0; i < series.length; i++) {
        final k = seriesKeys[i];
        seriesMap.putIfAbsent(k[0], () => []).add(_Entry(series[i], k[1].isEmpty ? null : k[1], k[0], k[2].isEmpty ? const [] : k[2].split('\n'), k[3].isEmpty ? const [] : k[3].split('\n')));
      }

      if (_playlistId == playlistId) {
        _movies = movieMap;
        _moviesByGroup = byGroup;
        _series = seriesMap;
        _movieById = {for (final m in movies) m.streamId: m};
        _seriesById = {for (final x in series) x.seriesId: x};
        _moviesByYear = {};
        _moviesByFirst = {};
        _seriesByFirst = {};
        for (final list in movieMap.values) {
          for (final e in list) {
            final y = int.tryParse(e.year ?? '');
            if (y != null) _moviesByYear.putIfAbsent(y, () => []).add(e);
            for (final f in {for (final sg in e.segments) if (sg.isNotEmpty) sg.first}) {
              _moviesByFirst.putIfAbsent(f, () => []).add(e);
            }
          }
        }
        for (final list in seriesMap.values) {
          for (final e in list) {
            for (final f in {for (final sg in e.segments) if (sg.isNotEmpty) sg.first}) {
              _seriesByFirst.putIfAbsent(f, () => []).add(e);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('CatalogIndex load error: $e');
    }
  }

  static List<List<String>> _parseAll(List<String> names) {
    return names.map((n) {
      final p = TitleNormalizer.parse(n);
      final parts = p.title
          .split(RegExp(r'\s[-–|]\s|:|\(|\)|\[|\]'))
          .map(TitleNormalizer.normalizeKey)
          .where((k) => k.isNotEmpty && k != p.key)
          .toSet()
          .join('\n');
      final strong = _strongParts(n).where((k) => k != p.key).toSet().join('\n');
      return [p.key, p.year ?? '', parts, strong, p.groupKey];
    }).toList();
  }

  // Année entre parenthèses ou qualité placée AU MILIEU du nom : c'est là que
  // le fournisseur colle le titre original ("Titre FR (2025) Titre EN").
  static final _strongSplit = RegExp(
    r'\(\s*(?:19|20)\d{2}[^)]*\)|\s+(?:4K|UHD|FHD|HD|SD|3D)(?=\s+\S)',
    caseSensitive: false,
  );

  static List<String> _strongParts(String raw) {
    var s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceFirst(RegExp(r'^(?:\s*[\[|][^\]|]{1,12}[\]|])+\s*'), '');
    s = s.replaceFirst(RegExp(r'\s\|[^|]+\|?\s*$'), '');
    final pieces = s.split(_strongSplit);
    if (pieces.length < 2) return const [];
    final out = <String>[];
    var headHasNumber = false;
    for (var i = 0; i < pieces.length; i++) {
      final piece = pieces[i].trim();
      if (piece.isEmpty) continue;
      // "Rocky 2 HD : La Revanche" : la suite d'un sous-titre n'est pas un titre.
      if (out.isNotEmpty && RegExp(r'^[:\-–,]').hasMatch(piece)) continue;
      final k = TitleNormalizer.normalizeKey(piece);
      if (k.isEmpty) continue;
      final tk = tokensOf(k);
      if (out.isEmpty) {
        headHasNumber = tk.any(_number.hasMatch);
      } else if (headHasNumber && tk.length <= 2) {
        // "L'Âge de glace 3 HD Ice Age" : "Ice Age" est le nom de la saga,
        // pas celui de ce film.
        continue;
      }
      out.add(k);
    }
    return out;
  }

  static bool _yearMatches(String? a, String? b) {
    if (a == null || b == null) return true;
    final ya = int.tryParse(a);
    final yb = int.tryParse(b);
    if (ya == null || yb == null) return a == b;
    return (ya - yb).abs() <= 1; // tolère un an d'écart (sortie FR / US)
  }

  /// Meilleur titre parmi les catégories données du fournisseur (ex. sa
  /// catégorie « OSCARS ») : la catégorie limite le choix, donc on peut
  /// être moins strict sur le nom.
  static Future<ContentItem?> bestInCategories(
    Set<String> categoryIds,
    List<String> titles, {
    required bool isTv,
    String? year,
  }) async {
    await ensureLoaded();
    if (categoryIds.isEmpty) return null;
    final targets = [
      for (final t in titles)
        if (tokensOf(TitleNormalizer.normalizeKey(t)).isNotEmpty) tokensOf(TitleNormalizer.normalizeKey(t)),
    ];
    if (targets.isEmpty) return null;
    final y = int.tryParse(year ?? '');
    double best = 0;
    ContentItem? bestItem;
    void consider(String? cat, String? itemYear, List<List<String>> segments, ContentItem Function() make) {
      if (cat == null || !categoryIds.contains(cat)) return;
      final iy = int.tryParse(itemYear ?? '');
      if (y != null && iy != null && (iy - y).abs() > 1) return;
      for (final t in targets) {
        final sc = bestScore(t, segments);
        if (sc > best) {
          best = sc;
          bestItem = make();
        }
      }
    }

    if (isTv) {
      for (final list in _series.values) {
        for (final e in list) {
          consider(e.item.categoryId, e.year, e.segments, () => seriesToItem(e.item));
        }
      }
    } else {
      for (final list in _movies.values) {
        for (final e in list) {
          consider(e.item.categoryId, e.year, e.segments, () => movieToItem(e.item));
        }
      }
    }
    return best >= 0.75 ? bestItem : null;
  }

  /// Les [n] noms du fournisseur les plus proches (pour le rapport).
  static Future<List<(String, double)>> nearest(List<String> titles, {bool isTv = false, int n = 3}) async {
    await ensureLoaded();
    final targets = [
      for (final t in titles)
        if (tokensOf(TitleNormalizer.normalizeKey(t)).isNotEmpty) tokensOf(TitleNormalizer.normalizeKey(t)),
    ];
    final scored = <(String, double)>[];
    void add(String name, List<List<String>> seg) {
      var best = 0.0;
      for (final t in targets) {
        final sc = bestScore(t, seg);
        if (sc > best) best = sc;
      }
      if (best >= 0.3) scored.add((name, best));
    }

    if (isTv) {
      for (final l in _series.values) {
        for (final e in l) {
          add(e.item.name, e.segments);
        }
      }
    } else {
      for (final l in _movies.values) {
        for (final e in l) {
          add(e.item.name, e.segments);
        }
      }
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(n).toList();
  }

  static int get movieCount => _movieById.length;
  static int get seriesCount => _seriesById.length;

  static ContentItem movieToItem(VodStream x) => ContentItem(
        x.streamId,
        x.name,
        x.streamIcon,
        ContentType.vod,
        containerExtension: x.containerExtension,
        vodStream: x,
      );

  static ContentItem seriesToItem(SeriesStream x) => ContentItem(
        x.seriesId,
        x.name,
        x.cover ?? '',
        ContentType.series,
        seriesStream: x,
      );

  /// Toutes les versions disponibles d'un film (meilleure qualité d'abord).
  static Future<List<ContentItem>> movieVersions(String rawName) async {
    await ensureLoaded();
    final p = TitleNormalizer.parse(rawName);
    // Même titre, qu'il soit suivi ou non du titre original.
    final entries = <_Entry<VodStream>>{
      ...?_movies[p.key],
      ...?_movies[p.groupKey],
      ...?_moviesByGroup[p.groupKey],
    };
    final items = entries
        .where((e) => _yearMatches(p.year, e.year))
        .map((e) => movieToItem(e.item))
        .toList();
    return ContentGrouping.sortVersions(items);
  }

  /// Toutes les versions d'une série (FHD, SD, MULTI...).
  static Future<List<ContentItem>> seriesVersions(String rawName) async {
    await ensureLoaded();
    final p = TitleNormalizer.parse(rawName);
    final entries = _series[p.key] ?? const <_Entry<SeriesStream>>[];
    final items = entries
        .where((e) => _yearMatches(p.year, e.year))
        .map((e) => seriesToItem(e.item))
        .toList();
    return ContentGrouping.sortVersions(items);
  }

  /// Cherche un film par titre (et titre original) + année facultative.
  static Future<List<ContentItem>> findMovies(
    List<String> titles, {
    String? year,
    String? originalLanguage,
  }) async {
    final c = await movieCandidates(
      titles,
      year: year,
      originalLanguage: originalLanguage,
    );
    return c.map((e) => e.$1).toList();
  }

  /// Candidats pour un film, avec l'année trouvée dans leur nom (ou null).
  static Future<List<(ContentItem, String?, double)>> movieCandidates(
    List<String> titles, {
    String? year,
    String? originalLanguage,
  }) async {
    await ensureLoaded();
    final seen = <String>{};
    final out = <(ContentItem, String?, double)>[];
    void add(_Entry<VodStream> e, [double score = 1.0]) {
      if (seen.add(e.item.streamId)) out.add((movieToItem(e.item), e.year, score));
    }

    // 1. Même titre, même année (à un an près).
    // Titre en écriture non latine (japonais, arabe...) : clé vide, ne
    // correspond à rien (sinon "万引き家族" trouvait un film nommé "%").
    titles = [for (final t in titles) if (TitleNormalizer.normalizeKey(t).isNotEmpty) t];
    if (titles.isEmpty) return out;
    for (final t in titles) {
      final key = TitleNormalizer.normalizeKey(t);
      for (final e in _movies[key] ?? const <_Entry<VodStream>>[]) {
        if (_yearMatches(year, e.year)) add(e);
      }
    }
    final y = int.tryParse(year ?? '');
    if (out.isNotEmpty || y == null) return out;

    // 2. Même titre, sortie française plus tardive (films étrangers :
    //    Ghibli, films coréens...). Pas pour les films américains (remakes).
    if (originalLanguage != null && originalLanguage != 'en') {
      for (final t in titles) {
        final key = TitleNormalizer.normalizeKey(t);
        for (final e in _movies[key] ?? const <_Entry<VodStream>>[]) {
          final ey = int.tryParse(e.year ?? '');
          if (ey != null && ey - y > 1 && ey - y <= 12) add(e);
        }
      }
      if (out.isNotEmpty) return out;
    }

    // 3. Titre proche (sous-titre, numéro, article différents, ou nom
    //    bilingue "Titre FR Titre EN"). Même année si elle est connue ;
    //    sans année, la vérification se fait ensuite (affiche / fiche).
    final targets = titles
        .map((t) => tokensOf(TitleNormalizer.normalizeKey(t)))
        .where((t) => t.isNotEmpty)
        .toList();
    final scored = <(_Entry<VodStream>, double)>[];
    var top = 0.0;
    for (final tk in targets) {
      for (final e in _moviesByFirst[tk.first] ?? const <_Entry<VodStream>>[]) {
        final ey = int.tryParse(e.year ?? '');
        // "Wonder Woman 1984" : l'année fait partie du titre.
        final yearInTitle = e.year != null && tk.last == e.year;
        if (!yearInTitle && ey != null && (ey - y).abs() > 1) continue;
        final sc = yearInTitle ? similarity(tk, [...e.tokens, e.year!]) : bestScore(tk, e.segments);
        if (sc >= 0.6) {
          scored.add((e, sc));
          if (sc > top) top = sc;
        }
      }
    }
    for (final c in scored) {
      if (c.$2 >= top - 0.05) add(c.$1, c.$2);
    }
    return out;
  }

  /// Cherche une série par titre (et titre original).
  static Future<List<ContentItem>> findSeries(List<String> titles) async {
    await ensureLoaded();
    titles = [for (final t in titles) if (TitleNormalizer.normalizeKey(t).isNotEmpty) t];
    final seen = <String>{};
    final out = <ContentItem>[];
    for (final t in titles) {
      final key = TitleNormalizer.normalizeKey(t);
      for (final e in _series[key] ?? const <_Entry<SeriesStream>>[]) {
        if (seen.add(e.item.seriesId)) out.add(seriesToItem(e.item));
      }
    }
    if (out.isNotEmpty) return out;

    // Titre proche (au moins 2 mots significatifs, très ressemblant),
    // y compris les noms bilingues "Titre FR Titre EN".
    final targets = titles
        .map((t) => tokensOf(TitleNormalizer.normalizeKey(t)))
        .where((t) => t.length >= 2)
        .toList();
    if (targets.isEmpty) return out;
    var best = 0.0;
    String? bestKey;
    for (final tk in targets) {
      for (final e in _seriesByFirst[tk.first] ?? const <_Entry<SeriesStream>>[]) {
        final sc = bestScore(tk, e.segments);
        if (sc > best) {
          best = sc;
          bestKey = e.key;
        }
      }
    }
    if (bestKey != null && best >= 0.75) {
      for (final e in _series[bestKey]!) {
        if (seen.add(e.item.seriesId)) out.add(seriesToItem(e.item));
      }
    }
    return out;
  }

  /// Retrouve un élément du catalogue courant à partir de son nom
  /// (utilisé pour les favoris enregistrés avec un autre abonnement).
  static Future<ContentItem?> findByName(
    String rawName,
    ContentType type,
  ) async {
    await ensureLoaded();
    final p = TitleNormalizer.parse(rawName);
    if (type == ContentType.vod) {
      final versions = await movieVersions(rawName);
      if (versions.isEmpty) return null;
      final main = versions.first;
      main.variants = versions;
      return main;
    }
    if (type == ContentType.series) {
      final entries = _series[p.key] ?? const <_Entry<SeriesStream>>[];
      for (final e in entries) {
        if (_yearMatches(p.year, e.year)) return seriesToItem(e.item);
      }
    }
    return null;
  }
}
