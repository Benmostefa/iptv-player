import 'package:another_iptv_player/widgets/tv_tap.dart';
import 'package:another_iptv_player/utils/image_utils.dart';
import 'dart:async';

import 'package:another_iptv_player/data/discovery_catalog.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/screens/discovery/discovery_widgets.dart';
import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/services/kids_mode.dart';
import 'package:another_iptv_player/services/omdb_service.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:another_iptv_player/widgets/favorite_list_buttons.dart';
import 'package:another_iptv_player/widgets/tmdb_key_dialog.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:another_iptv_player/data/saga_lore.dart';
import 'package:another_iptv_player/screens/discovery/saga_universe_screen.dart';
import 'package:another_iptv_player/screens/discovery/continue_watching_row.dart';
import 'package:another_iptv_player/services/backup_service.dart';
import 'package:another_iptv_player/services/saga_theme_player.dart';
import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/services/trakt_service.dart';
import 'package:another_iptv_player/services/tvmaze_service.dart';
import 'package:another_iptv_player/services/watch_history_service.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Page d'accueil Films ou Séries : grande bannière, Top 10, tendances,
/// sagas, studios, récompenses, mieux notés, prochaines sorties.
class HomeFeed extends StatefulWidget {
  final bool isTv;
  final Future<List<ContentItem>> providerNew;
  final void Function(String filterId) onOpenFilter;

  /// Catégories du fournisseur (id, nom, nombre de titres).
  final List<(String, String, int)> providerCategories;

  const HomeFeed({
    super.key,
    required this.isTv,
    required this.providerNew,
    required this.onOpenFilter,
    this.providerCategories = const [],
  });

  @override
  State<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<HomeFeed> {
  /// Contenus en arabe (nom en écriture arabe, mention « AR », ou
  /// catégorie arabe du fournisseur) : retirés de l'accueil.
  static final _arabicScript = RegExp(r'[\u0600-\u06FF]');
  static final _arabicCat = RegExp(
    r'arab|\bar\b|عرب|egypt|égypt|maghreb|khaleej|ramadan|[\u0600-\u06FF]',
    caseSensitive: false,
  );
  Set<String>? _arabicCatIds;

  bool _isArabic(ContentItem i) {
    _arabicCatIds ??= {
      for (final c in widget.providerCategories)
        if (_arabicCat.hasMatch(c.$2)) c.$1,
    };
    if (_arabicScript.hasMatch(i.name)) return true;
    if (TitleNormalizer.parse(i.name).languages.contains('AR')) return true;
    final cat = i.vodStream?.categoryId ?? i.seriesStream?.categoryId;
    return cat != null && _arabicCatIds!.contains(cat);
  }

  static final _heroRe = RegExp(r'h[ée]ro|marvel|\bdc\b|comics?', caseSensitive: false);
  static final _awardRe = RegExp(
    r'oscar|palme|cannes|c[ée]sar|golden|globe|emmy|r[ée]compens|award|prim[ée]',
    caseSensitive: false,
  );

  List<(String, String, int)> get _heroCats =>
      widget.providerCategories.where((c) => _heroRe.hasMatch(c.$2)).toList();
  List<(String, String, int)> get _awardCats =>
      widget.providerCategories.where((c) => _awardRe.hasMatch(c.$2)).toList();

  static String _cleanCat(String name) =>
      name.replaceAll(RegExp(r'^[^A-Za-zÀ-ÿ0-9]+|\|'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _awardArtFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('palme') || n.contains('cannes')) return 'Parasite|2019';
    if (n.contains('globe')) return 'Oppenheimer|2023';
    if (n.contains('emmy')) return 'Shōgun';
    if (n.contains('sar')) return 'Anatomie d\'une chute|2023';
    return 'Oppenheimer|2023';
  }



  bool? _configured;
  late Future<List<DiscoveryEntry>> _top;
  late Future<List<DiscoveryEntry>> _trendingDay;
  late Future<List<DiscoveryEntry>> _topRated;
  bool _trakt = false;
  Future<List<DiscoveryEntry>>? _traktWatchlist;
  Future<List<DiscoveryEntry>>? _traktReco;
  Future<List<ContentItem>>? _newEpisodes;
  late Future<List<DiscoveryEntry>> _upcoming;

  @override
  void initState() {
    super.initState();
    _init();
    TmdbService.keyRevision.addListener(_onKeyChanged);
  }

  void _onKeyChanged() {
    if (mounted && _configured != true) _init();
  }

  @override
  void dispose() {
    TmdbService.keyRevision.removeListener(_onKeyChanged);
    super.dispose();
  }

  Future<void> _init() async {
    final ok = await TmdbService.instance.isConfigured;
    if (!mounted) return;
    if (ok) {
      _top = DiscoveryService.trendingWeek(widget.isTv);
      _trendingDay = DiscoveryService.trendingDay(widget.isTv);
      _topRated = DiscoveryService.topRated(widget.isTv);
      _upcoming = DiscoveryService.upcoming(widget.isTv);
      _trakt = await TraktService.isConnected;
      if (_trakt) {
        _traktWatchlist = TraktSync.watchlist(widget.isTv);
        _traktReco = TraktSync.recommendations(widget.isTv);
      }
    }
    if (widget.isTv) _newEpisodes = _loadNewEpisodes();
    if (!mounted) return;
    setState(() => _configured = ok);
  }

  /// Séries suivies (favoris + regardées) avec un épisode sorti cette
  /// semaine ou annoncé dans le mois (TVmaze).
  Future<List<ContentItem>> _loadNewEpisodes() async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return const [];
    final db = getIt<AppDatabase>();
    final favs = await (db.select(db.favorites)
          ..where((t) => t.playlistId.equals(playlist.id))
          ..where((t) => t.contentType.equals(ContentType.series.index)))
        .get();
    final seen = <String>{};
    final shows = <ContentItem>[];
    for (final f in favs) {
      if (seen.add(TvmazeService.keyOf(f.name))) {
        final it = await CatalogIndex.findByName(f.name, ContentType.series);
        if (it != null) shows.add(it);
      }
    }
    final hist = await WatchHistoryService().getContinueWatching(playlist.id);
    for (final h in hist) {
      if (h.contentType != ContentType.series || h.seriesId == null) continue;
      final name = await _seriesName(db, playlist.id, h.seriesId!);
      if (name != null && seen.add(TvmazeService.keyOf(name))) {
        final it = await CatalogIndex.findByName(name, ContentType.series);
        if (it != null) shows.add(it);
      }
    }
    final infos = await DiscoveryService.pool(shows.take(40).toList(), 6, (ContentItem c) => TvmazeService.show(c.name));
    final out = <(ContentItem, TvShowInfo)>[];
    for (var i = 0; i < infos.length; i++) {
      final info = infos[i];
      if (info == null) continue;
      final next = info.next?.airdate;
      if (info.hasNewEpisode() || (next != null && next.difference(DateTime.now()).inDays <= 30)) {
        out.add((shows[i], info));
      }
    }
    out.sort((a, b) => (a.$2.hasNewEpisode() ? 0 : 1).compareTo(b.$2.hasNewEpisode() ? 0 : 1));
    _episodeInfo = {for (final o in out) o.$1.id: o.$2};
    return [for (final o in out) o.$1];
  }

  Map<String, TvShowInfo> _episodeInfo = {};

  static Future<String?> _seriesName(AppDatabase db, String playlistId, String seriesId) async {
    final row = await (db.select(db.seriesStreams)
          ..where((t) => t.playlistId.equals(playlistId))
          ..where((t) => t.seriesId.equals(seriesId)))
        .getSingleOrNull();
    return row?.name;
  }

  @override
  Widget build(BuildContext context) {
    if (_configured == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final sagas = widget.isTv ? DiscoveryCatalog.seriesSagas : DiscoveryCatalog.movieSagas;
    final studios = widget.isTv ? DiscoveryCatalog.seriesStudios : DiscoveryCatalog.movieStudios;
    final awards = widget.isTv ? DiscoveryCatalog.seriesAwards : DiscoveryCatalog.movieAwards;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (_configured!)
          FutureBuilder<List<DiscoveryEntry>>(
            future: _top,
            builder: (context, snap) {
              final items = (snap.data ?? [])
                  .where((e) => e.tmdb.backdropUrl != null)
                  .take(6)
                  .toList();
              if (snap.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 300,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (items.isEmpty) return const SizedBox.shrink();
              return HeroCarousel(entries: items);
            },
          )
        else
          _TmdbHint(onConfigured: _init),
        const SizedBox(height: 16),
        ContinueWatchingRow(isTv: widget.isTv),

        if (_configured!)
          _futureRow(
            future: _top,
            title: widget.isTv
                ? 'Top 10 des séries les plus regardées cette semaine'
                : 'Top 10 des films les plus regardés cette semaine',
            icon: Icons.emoji_events,
            height: 230,
            builder: (entries) => [
              for (var i = 0; i < entries.length && i < 10; i++)
                NumberedPosterTile(rank: i + 1, item: entries[i].item!),
            ],
          ),

        FutureBuilder<List<ContentItem>>(
          future: widget.providerNew,
          builder: (context, snap) => DiscoveryRow(
            title: 'Nouveautés de ton fournisseur',
            icon: Icons.fiber_new,
            onSeeAll: () => widget.onOpenFilter('__new__'),
            children: [
              for (final item in (snap.data ?? const <ContentItem>[]).where((i) => !_isArabic(i)).take(25))
                PosterTile(item: item, width: rowPosterWidth(context)),
            ],
          ),
        ),

        if (_configured!)
          _futureRow(
            future: _trendingDay,
            title: 'Tendances du jour',
            icon: Icons.local_fire_department,
            builder: (entries) => [
              for (final e in entries.take(25))
                PosterTile(item: e.item!, width: rowPosterWidth(context)),
            ],
          ),

        if (_newEpisodes != null)
          FutureBuilder<List<ContentItem>>(
            future: _newEpisodes,
            builder: (context, snap) {
              final list = snap.data ?? const <ContentItem>[];
              if (list.isEmpty) return const SizedBox.shrink();
              return DiscoveryRow(
                title: 'Nouveaux épisodes de tes séries',
                icon: Icons.new_releases,
                children: [
                  for (final c in list) _EpisodeTile(item: c, info: _episodeInfo[c.id]!, width: rowPosterWidth(context)),
                ],
              );
            },
          ),

        if (_trakt && _traktWatchlist != null)
          _futureRow(
            future: _traktWatchlist!,
            title: 'Ma liste Trakt',
            icon: Icons.bookmark,
            builder: (entries) => [
              for (final e in entries) PosterTile(item: e.item!, width: rowPosterWidth(context)),
            ],
          ),

        if (_trakt && _traktReco != null)
          _futureRow(
            future: _traktReco!,
            title: 'Recommandé pour toi (Trakt)',
            icon: Icons.auto_awesome,
            builder: (entries) => [
              for (final e in entries) PosterTile(item: e.item!, width: rowPosterWidth(context)),
            ],
          ),

        DiscoveryRow(
          title: 'Sagas',
          icon: Icons.collections_bookmark,
          height: 140,
          onSeeAll: () => widget.onOpenFilter('__sagas__'),
          children: [
            // Catégories « super-héros » de ton fournisseur, en tête des sagas.
            for (final c in _heroCats)
              ProviderCategoryTile(
                name: _cleanCat(c.$2),
                count: c.$3,
                artFrom: 'Avengers: Endgame|2019',
                color: const Color(0xFFB71C1C),
                icon: Icons.bolt,
                onTap: () => widget.onOpenFilter(c.$1),
              ),
            for (final s in sagas) SagaTile(saga: s),
          ],
        ),

        if (!widget.isTv)
          DiscoveryRow(
            title: 'Personnages',
            icon: Icons.face,
            height: 150,
            children: [for (final c in DiscoveryCatalog.characters) CharacterCircle(character: c)],
          ),

        DiscoveryRow(
          title: widget.isTv ? 'Chaînes et plateformes' : 'Studios',
          icon: Icons.business,
          height: 140,
          onSeeAll: () => widget.onOpenFilter('__studios__'),
          children: [for (final s in studios) StudioTile(studio: s)],
        ),

        DiscoveryRow(
          title: 'Récompenses',
          icon: Icons.military_tech,
          height: 140,
          onSeeAll: () => widget.onOpenFilter('__awards__'),
          children: [
            // Catégories « Oscars », « Palme d'or »... de ton fournisseur.
            for (final c in _awardCats)
              ProviderCategoryTile(
                name: _cleanCat(c.$2),
                count: c.$3,
                artFrom: _awardArtFor(c.$2),
                color: const Color(0xFF8D6E00),
                icon: Icons.emoji_events,
                gold: true,
                onTap: () => widget.onOpenFilter(c.$1),
              ),
            for (final a in awards) AwardTile(award: a),
          ],
        ),

        if (_configured!)
          _futureRow(
            future: _topRated,
            title: 'Les mieux notés de tous les temps',
            icon: Icons.star,
            builder: (entries) => [
              for (final e in entries.take(30))
                PosterTile(item: e.item!, width: rowPosterWidth(context)),
            ],
          ),

        if (_configured!)
          FutureBuilder<List<DiscoveryEntry>>(
            future: _upcoming,
            builder: (context, snap) => DiscoveryRow(
              title: widget.isTv ? 'Nouvelles saisons en cours' : 'Bientôt au cinéma',
              icon: Icons.upcoming,
              height: 270,
              onSeeAll: () => widget.onOpenFilter('__upcoming__'),
              children: [
                for (final e in (snap.data ?? const <DiscoveryEntry>[]).take(25))
                  InfoPosterTile(entry: e),
              ],
            ),
          ),
      ],
    );
  }

  Widget _futureRow({
    required Future<List<DiscoveryEntry>> future,
    required String title,
    required List<Widget> Function(List<DiscoveryEntry>) builder,
    IconData? icon,
    double height = 230,
  }) {
    return FutureBuilder<List<DiscoveryEntry>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SizedBox(
            height: height + 50,
            child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final entries = (snap.data ?? []).where((e) => e.available).toList();
        return DiscoveryRow(
          title: title,
          icon: icon,
          height: height,
          children: builder(entries),
        );
      },
    );
  }
}

class _TmdbHint extends StatelessWidget {
  final VoidCallback onConfigured;
  const _TmdbHint({required this.onConfigured});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.movie_filter, size: 32),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Top 10, sagas, Oscars, studios…',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              "Tout l'accueil a besoin de ta clé TMDB. Le plus simple : reprends la sauvegarde "
              "créée sur ton PC (Réglages → Créer une sauvegarde) : clé, favoris et reprise de lecture d'un coup.",
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.restore),
                  label: const Text('Reprendre la sauvegarde du PC'),
                  onPressed: () async {
                    final msg = await BackupService.import();
                    if (msg != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                    }
                    if (await TmdbService.instance.isConfigured) onConfigured();
                  },
                ),
                OutlinedButton(
                  onPressed: () async {
                    if (await showTmdbKeyDialog(context)) onConfigured();
                  },
                  child: const Text('Saisir la clé'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Grande bannière défilante (image du film en fond + dégradé).
class HeroCarousel extends StatefulWidget {
  final List<DiscoveryEntry> entries;
  const HeroCarousel({super.key, required this.entries});

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  final _page = PageController();
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!_page.hasClients || widget.entries.isEmpty) return;
      final next = (_index + 1) % widget.entries.length;
      _page.animateToPage(next, duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final maxH = (size.height * 0.58).clamp(320.0, 760.0);
    final height = (size.width * 0.42).clamp(260.0, maxH);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.entries.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => _HeroSlide(entry: widget.entries[i]),
          ),
          Positioned(
            right: 24,
            bottom: 16,
            child: Row(
              children: [
                for (var i = 0; i < widget.entries.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index ? Colors.white : Colors.white38,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroSlide extends StatelessWidget {
  final DiscoveryEntry entry;
  const _HeroSlide({required this.entry});

  @override
  Widget build(BuildContext context) {
    final t = entry.tmdb;
    final item = entry.item!;
    final wide = MediaQuery.of(context).size.width > 700;
    return Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: KidsMode.revision,
          builder: (context, _, __) {
            final hide = KidsMode.enabled.value &&
                !KidsMode.isRevealed(item) &&
                (KidsMode.heuristicUnsafe(item) || (KidsMode.cached(item)?.unsafe ?? false));
            final img = AdaptiveBackdrop(url: t.backdropUrl!, verticalAlign: -0.6);
            return hide ? ColorFiltered(colorFilter: const ColorFilter.mode(Colors.black87, BlendMode.srcOver), child: img) : img;
          },
        ),
        // Dégradé pour que le texte reste lisible.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xF2000000), Color(0x99000000), Color(0x00000000)],
              stops: [0.0, 0.45, 0.8],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Theme.of(context).scaffoldBackgroundColor, Colors.transparent],
              stops: const [0.0, 0.35],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(wide ? 48 : 20, 24, 20, 40),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: wide ? 46 : 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (t.year != null)
                        Text(t.year!, style: const TextStyle(color: Colors.white70)),
                      if (t.vote > 0) ...[
                        const SizedBox(width: 12),
                        Icon(Icons.star_rounded, color: Colors.amber.shade400, size: 20),
                        const SizedBox(width: 4),
                        Text(
                          'TMDB ${t.vote.toStringAsFixed(1)}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                  if (wide && (t.overview ?? '').isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      t.overview!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, height: 1.4),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                        ),
                        onPressed: () => navigateByContentType(context, item),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Voir', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      FavoriteListButtons(item: item, compact: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tuile studio avec le logo récupéré sur TMDB.
class StudioTile extends StatelessWidget {
  final StudioDef studio;
  const StudioTile({super.key, required this.studio});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TmdbCompany?>(
      future: DiscoveryService.studioInfo(studio),
      builder: (context, snap) => BrandTile(
        name: studio.name,
        logoUrl: snap.data?.logoUrl,
        color: studio.color,
        tint: studio.tint,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DiscoveryGridScreen(
              title: studio.name,
              subtitle: studio.isTv ? 'Séries de la plateforme' : 'Films du studio',
              future: DiscoveryService.studio(studio),
              showMissing: false,
            ),
          ),
        ),
      ),
    );
  }
}

void openSaga(BuildContext context, SagaDef s) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => SagaScreen(saga: s)),
  );
}

/// Page d'une saga, avec choix de l'ordre : sortie ou chronologie.
class SagaScreen extends StatefulWidget {
  final SagaDef saga;
  const SagaScreen({super.key, required this.saga});

  @override
  State<SagaScreen> createState() => _SagaScreenState();
}

class _SagaScreenState extends State<SagaScreen> {
  bool _chrono = false;
  late Future<List<DiscoveryEntry>> _release;
  Future<List<DiscoveryEntry>>? _chronoFuture;
  late final Future<List<SagaActor>> _cast;
  late final SagaLore? _lore = SagaLore.of(widget.saga.name, widget.saga.isTv);
  bool _muted = false;
  bool _inUniverse = false;
  bool _paused = false;
  Timer? _watch;

  @override
  void initState() {
    super.initState();
    _release = DiscoveryService.saga(widget.saga);
    _cast = _release.then(DiscoveryService.sagaCast);
    SagaThemePlayer.isMuted().then((m) {
      if (mounted) setState(() => _muted = m);
    });
    SagaThemePlayer.play(widget.saga.name, widget.saga.isTv);
    // La musique se met en pause quand on ouvre un film, et reprend au retour.
    _watch = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted) return;
      final current = ModalRoute.of(context)?.isCurrent ?? true;
      final shouldPause = !current && !_inUniverse;
      if (shouldPause != _paused) {
        _paused = shouldPause;
        shouldPause ? SagaThemePlayer.pause() : SagaThemePlayer.resume();
      }
    });
  }

  @override
  void dispose() {
    _watch?.cancel();
    SagaThemePlayer.stop(widget.saga.name, widget.saga.isTv);
    super.dispose();
  }

  Future<void> _openUniverse() async {
    _inUniverse = true;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SagaUniverseScreen(saga: widget.saga, lore: _lore!)),
    );
    _inUniverse = false;
  }

  @override
  Widget build(BuildContext context) {
    final hasChrono = widget.saga.chronology.isNotEmpty;
    final future = _chrono
        ? (_chronoFuture ??= DiscoveryService.saga(widget.saga, chronological: true))
        : _release;
    final base = Theme.of(context);
    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorSchemeSeed: base.colorScheme.primary,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(widget.saga.name),
          actions: [
            IconButton(
              tooltip: _muted ? 'Remettre la musique' : 'Couper la musique',
              icon: Icon(_muted ? Icons.volume_off : Icons.volume_up),
              onPressed: () {
                setState(() => _muted = !_muted);
                SagaThemePlayer.setMuted(_muted);
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            _SagaBackground(saga: widget.saga),
            DiscoveryGrid(
              key: ValueKey(_chrono),
              future: future,
              headerSlivers: [
                SliverToBoxAdapter(
                  child: SagaHeader(
                    saga: widget.saga,
                    entries: future,
                    actions: [
                      if (_lore != null)
                        FilledButton.icon(
                          onPressed: _openUniverse,
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text("Explorer l'univers"),
                        ),
                      if (hasChrono)
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              icon: Icon(Icons.calendar_month),
                              label: Text('Ordre de sortie'),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: Icon(Icons.timeline),
                              label: Text("Ordre de l'histoire"),
                            ),
                          ],
                          selected: {_chrono},
                          onSelectionChanged: (v) => setState(() => _chrono = v.first),
                        ),
                    ],
                  ),
                ),
                SliverToBoxAdapter(child: SagaCastRow(cast: _cast, isTv: widget.saga.isTv)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Grande photo de la saga en fond de toute la page.
class _SagaBackground extends StatelessWidget {
  final SagaDef saga;
  const _SagaBackground({required this.saga});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({String? backdrop, String? logo})>(
      future: DiscoveryService.sagaArt(saga),
      builder: (context, art) => Stack(
        fit: StackFit.expand,
        children: [
          if (art.data?.backdrop != null)
            AdaptiveBackdrop(url: art.data!.backdrop!, verticalAlign: -0.3)
          else
            ColoredBox(color: saga.color),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x44000000), Color(0xAA000000), Color(0xEE000000)],
                stops: [0.0, 0.45, 0.8],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xCC000000), Color(0x00000000)],
                stops: [0.0, 0.65],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// En-tête d'une saga : logo, nombre de films, histoire (dépliable) et boutons.
class SagaHeader extends StatefulWidget {
  final SagaDef saga;
  final Future<List<DiscoveryEntry>> entries;
  final List<Widget> actions;
  const SagaHeader({super.key, required this.saga, required this.entries, this.actions = const []});

  @override
  State<SagaHeader> createState() => _SagaHeaderState();
}

class _SagaHeaderState extends State<SagaHeader> {
  late final Future<String?> _overview = _load();
  bool _expanded = false;

  Future<String?> _load() async {
    final saga = widget.saga;
    if (saga.description != null) return saga.description;
    if (saga.collectionQuery != null) {
      return TmdbService.instance.collectionOverview(saga.collectionQuery!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final saga = widget.saga;
    final size = MediaQuery.of(context).size;
    final top = MediaQuery.of(context).padding.top + kToolbarHeight;
    return Padding(
      padding: EdgeInsets.fromLTRB(32, top + size.height * 0.12, 32, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FutureBuilder<({String? backdrop, String? logo})>(
                future: DiscoveryService.sagaArt(saga),
                builder: (context, art) => art.data?.logo != null
                    ? SizedBox(
                        height: (size.height * 0.13).clamp(70.0, 130.0),
                        child: CachedNetworkImage(
                          imageUrl: art.data!.logo!,
                          fit: BoxFit.contain,
                          alignment: Alignment.centerLeft,
                        ),
                      )
                    : Text(
                        saga.name,
                        style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900),
                      ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<DiscoveryEntry>>(
                future: widget.entries,
                builder: (context, snap) {
                  final all = snap.data;
                  if (all == null) return const SizedBox.shrink();
                  final ok = all.where((e) => e.available).length;
                  return Text(
                    '${all.length} ${saga.isTv ? 'séries' : 'films'} · $ok dans ton abonnement',
                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700),
                  );
                },
              ),
              const SizedBox(height: 10),
              FutureBuilder<String?>(
                future: _overview,
                builder: (context, snap) => snap.data == null
                    ? const SizedBox.shrink()
                    : Text(
                        snap.data!,
                        maxLines: _expanded ? null : 3,
                        overflow: _expanded ? null : TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, height: 1.5, fontSize: 15.5),
                      ),
              ),
              if (_expanded) _StoryTimeline(entries: widget.entries),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white, padding: EdgeInsets.zero),
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(_expanded ? Icons.expand_less : Icons.menu_book),
                label: Text(_expanded ? 'Réduire' : "Lire toute l'histoire"),
              ),
              if (widget.actions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 12, runSpacing: 10, children: widget.actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// L'histoire film par film (résumés TMDB), dans l'ordre affiché.
class _StoryTimeline extends StatelessWidget {
  final Future<List<DiscoveryEntry>> entries;
  const _StoryTimeline({required this.entries});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<DiscoveryEntry>>(
      future: entries,
      builder: (context, snap) {
        final list = (snap.data ?? const <DiscoveryEntry>[])
            .where((e) => (e.tmdb.overview ?? '').trim().isNotEmpty)
            .toList();
        if (list.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in list)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 22,
                        child: Column(
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 5),
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: e.available ? Colors.greenAccent : Colors.white38,
                              ),
                            ),
                            Expanded(child: Container(width: 2, color: Colors.white24)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${e.tmdb.year ?? ''}  ·  ${e.tmdb.title}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                e.tmdb.overview!.trim(),
                                style: const TextStyle(color: Colors.white70, height: 1.45),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Acteurs présents dans plusieurs films de la saga.
class SagaCastRow extends StatefulWidget {
  final Future<List<SagaActor>> cast;
  final bool isTv;
  const SagaCastRow({super.key, required this.cast, required this.isTv});

  @override
  State<SagaCastRow> createState() => _SagaCastRowState();
}

class _SagaCastRowState extends State<SagaCastRow> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SagaActor>>(
      future: widget.cast,
      builder: (context, snap) {
        final list = snap.data ?? const <SagaActor>[];
        if (list.isEmpty) return const SizedBox(height: 12);
        return Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Présents tout au long de la saga',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 210,
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent && _scroll.hasClients) {
                      final target = (_scroll.offset + event.scrollDelta.dy + event.scrollDelta.dx)
                          .clamp(0.0, _scroll.position.maxScrollExtent);
                      _scroll.jumpTo(target);
                    }
                  },
                  child: ListView.separated(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 18),
                    itemBuilder: (context, i) {
                      final a = list[i];
                      return SizedBox(
                        width: 128,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ActorFilmographyScreen(
                                personId: a.id,
                                name: a.name,
                                photoUrl: a.photo,
                              ),
                            ),
                          ),
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 54,
                                backgroundColor: Colors.white12,
                                backgroundImage: a.photo != null ? CachedNetworkImageProvider(a.photo!) : null,
                                child: a.photo == null ? const Icon(Icons.person, size: 40) : null,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                              if (a.role != null)
                                Text(
                                  a.role!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                                ),
                              Text(
                                '${a.count} ${widget.isTv ? 'séries' : 'films'}',
                                style: const TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

void openAward(BuildContext context, AwardDef a) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => AwardScreen(award: a)),
  );
}

/// Lauréats d'une récompense, avec tri par année ou par nombre de trophées.
class AwardScreen extends StatefulWidget {
  final AwardDef award;
  const AwardScreen({super.key, required this.award});

  @override
  State<AwardScreen> createState() => _AwardScreenState();
}

class _AwardScreenState extends State<AwardScreen> {
  late final Future<List<DiscoveryEntry>> _future;
  DiscoverySort _sort = DiscoverySort.yearDesc;

  @override
  void initState() {
    super.initState();
    _future = DiscoveryService.award(widget.award);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.award;
    return Scaffold(
      appBar: AppBar(
        title: Text('${a.name} · ${a.subtitle}'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<DiscoverySort>(
              segments: [
                const ButtonSegment(
                  value: DiscoverySort.yearDesc,
                  icon: Icon(Icons.arrow_downward),
                  label: Text('Plus récents'),
                ),
                const ButtonSegment(
                  value: DiscoverySort.yearAsc,
                  icon: Icon(Icons.arrow_upward),
                  label: Text('Plus anciens'),
                ),
                ButtonSegment(
                  value: DiscoverySort.wins,
                  icon: const Icon(Icons.emoji_events),
                  label: Text(a.isTv ? "Nombre d'Emmys" : "Nombre d'Oscars"),
                ),
              ],
              selected: {_sort},
              onSelectionChanged: (v) => setState(() => _sort = v.first),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          FutureBuilder<String?>(
            future: OmdbService.instance.getApiKey(),
            builder: (context, snap) => snap.connectionState == ConnectionState.done && snap.data == null
                ? const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      'Astuce : ajoute la clé OMDb (Réglages → Note IMDb) pour voir le nombre de trophées de chaque titre.',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Expanded(child: DiscoveryGrid(key: ValueKey(_sort), future: _future, sort: _sort)),
        ],
      ),
    );
  }
}

/// Page "Sagas" (grille de toutes les sagas).
class SagasPage extends StatelessWidget {
  final bool isTv;
  const SagasPage({super.key, required this.isTv});

  @override
  Widget build(BuildContext context) {
    final sagas = isTv ? DiscoveryCatalog.seriesSagas : DiscoveryCatalog.movieSagas;
    return _TileGrid(children: [for (final s in sagas) SagaTile(saga: s)]);
  }
}

class StudiosPage extends StatelessWidget {
  final bool isTv;
  const StudiosPage({super.key, required this.isTv});

  @override
  Widget build(BuildContext context) {
    final studios = isTv ? DiscoveryCatalog.seriesStudios : DiscoveryCatalog.movieStudios;
    return _TileGrid(children: [for (final s in studios) StudioTile(studio: s)]);
  }
}

class AwardsPage extends StatelessWidget {
  final bool isTv;
  const AwardsPage({super.key, required this.isTv});

  @override
  Widget build(BuildContext context) {
    final awards = isTv ? DiscoveryCatalog.seriesAwards : DiscoveryCatalog.movieAwards;
    return _TileGrid(children: [for (final a in awards) AwardTile(award: a)]);
  }
}

class UpcomingPage extends StatelessWidget {
  final bool isTv;
  const UpcomingPage({super.key, required this.isTv});

  @override
  Widget build(BuildContext context) =>
      DiscoveryGrid(future: DiscoveryService.upcoming(isTv));
}

/// Réalisateurs (films) ou créateurs (séries) + recherche.
class DirectorsPage extends StatelessWidget {
  final bool isTv;
  const DirectorsPage({super.key, required this.isTv});

  @override
  Widget build(BuildContext context) {
    final names = isTv ? DiscoveryCatalog.showrunners : DiscoveryCatalog.directors;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ActorSearchScreen()),
              ),
              icon: const Icon(Icons.search),
              label: const Text('Chercher un réalisateur, un acteur…'),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              mainAxisExtent: 170,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => _PersonTile(name: names[i]),
              childCount: names.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _PersonTile extends StatelessWidget {
  final String name;
  const _PersonTile({required this.name});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TmdbPerson?>(
      future: TmdbService.instance.findPerson(name),
      builder: (context, snap) {
        final p = snap.data;
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: p == null
              ? null
              : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ActorFilmographyScreen(
                        personId: p.id,
                        name: p.name,
                        photoUrl: p.photoUrl,
                      ),
                    ),
                  ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 56,
                backgroundColor: Colors.grey.shade800,
                backgroundImage: p?.photoUrl != null ? CachedNetworkImageProvider(p!.photoUrl!) : null,
                child: p?.photoUrl == null ? const Icon(Icons.person, size: 40) : null,
              ),
              const SizedBox(height: 8),
              Text(
                name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TileGrid extends StatelessWidget {
  final List<Widget> children;
  const _TileGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 340,
        childAspectRatio: 16 / 9,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: children.length,
      itemBuilder: (_, i) => children[i],
    );
  }
}

/// Tuile de saga : image du film + logo du titre.
class SagaTile extends StatelessWidget {
  final SagaDef saga;
  const SagaTile({super.key, required this.saga});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({String? backdrop, String? logo})>(
      future: DiscoveryService.sagaArt(saga),
      builder: (context, snap) => ArtTile(
        title: saga.name,
        subtitle: snap.data?.logo != null ? saga.name : null,
        backdropUrl: snap.data?.backdrop,
        logoUrl: snap.data?.logo,
        color: saga.color,
        onTap: () => openSaga(context, saga),
      ),
    );
  }
}

/// Tuile de récompense : image du dernier lauréat + nom en doré.
class AwardTile extends StatelessWidget {
  final AwardDef award;
  const AwardTile({super.key, required this.award});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: DiscoveryService.awardArt(award),
      builder: (context, snap) => ArtTile(
        title: award.name,
        subtitle: award.subtitle,
        backdropUrl: snap.data,
        color: award.color,
        badgeIcon: Icons.emoji_events,
        titleColor: const Color(0xFFE8C766),
        onTap: () => openAward(context, award),
      ),
    );
  }
}


/// Cercle d'un personnage (photo + nom) : un clic = tous ses films.
class CharacterCircle extends StatefulWidget {
  final CharacterDef character;
  const CharacterCircle({super.key, required this.character});

  @override
  State<CharacterCircle> createState() => _CharacterCircleState();
}

class _CharacterCircleState extends State<CharacterCircle> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.character;
    return SizedBox(
      width: 118,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: TvTap(
          onFocusChange: (f) => setState(() => _hover = f),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DiscoveryGridScreen(
                title: c.name,
                subtitle: 'Tous les films du personnage',
                future: DiscoveryService.character(c),
                showMissing: true,
              ),
            ),
          ),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 100,
                height: 100,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [c.color, Color.lerp(c.color, Colors.white, 0.4)!],
                  ),
                  boxShadow: [
                    if (_hover) BoxShadow(color: c.color.withValues(alpha: 0.8), blurRadius: 18),
                  ],
                ),
                child: ClipOval(
                  child: FutureBuilder<String?>(
                    future: DiscoveryService.characterPhoto(c),
                    builder: (context, snap) => snap.data == null
                        ? ColoredBox(
                            color: c.color,
                            child: Center(
                              child: Text(
                                c.name.characters.first,
                                style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                            ),
                          )
                        : CachedNetworkImage(
                            imageUrl: snap.data!,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, -0.6),
                            memCacheWidth: 240,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                c.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: _hover ? FontWeight.w800 : FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Tuile d'une catégorie du fournisseur (ex. « OSCARS », « Super-héros »)
/// avec une image de film en fond.
class ProviderCategoryTile extends StatelessWidget {
  final String name;
  final int count;
  final String artFrom;
  final Color color;
  final IconData icon;
  final bool gold;
  final VoidCallback onTap;
  const ProviderCategoryTile({
    super.key,
    required this.name,
    required this.count,
    required this.artFrom,
    required this.color,
    required this.icon,
    required this.onTap,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: DiscoveryService.backdropOf(artFrom),
      builder: (context, snap) => ArtTile(
        title: name.toUpperCase(),
        subtitle: count > 0 ? 'Ton fournisseur · $count titres' : 'Ton fournisseur',
        backdropUrl: snap.data,
        color: color,
        badgeIcon: icon,
        titleColor: gold ? const Color(0xFFE8C766) : Colors.white,
        onTap: onTap,
      ),
    );
  }
}


/// Couverture d'une série avec son épisode : « Nouveau : S03E05 » ou
/// « S03E06 le 12/12 ».
class _EpisodeTile extends StatelessWidget {
  final ContentItem item;
  final TvShowInfo info;
  final double width;
  const _EpisodeTile({required this.item, required this.info, required this.width});

  @override
  Widget build(BuildContext context) {
    final isNew = info.hasNewEpisode();
    final ep = isNew ? info.previous! : info.next!;
    final d = ep.airdate;
    final label = isNew
        ? 'Nouveau : ${ep.code}'
        : '${ep.code} le ${d == null ? '?' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}'}';
    return SizedBox(
      width: width,
      child: Stack(
        children: [
          PosterTile(item: item, width: width),
          Positioned(
            left: 6,
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: isNew ? const Color(0xFFE50914) : Colors.black87,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
