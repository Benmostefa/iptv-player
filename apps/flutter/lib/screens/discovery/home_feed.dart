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
import 'package:flutter/material.dart';

/// Page d'accueil Films ou Séries : grande bannière, Top 10, tendances,
/// sagas, studios, récompenses, mieux notés, prochaines sorties.
class HomeFeed extends StatefulWidget {
  final bool isTv;
  final Future<List<ContentItem>> providerNew;
  final void Function(String filterId) onOpenFilter;

  const HomeFeed({
    super.key,
    required this.isTv,
    required this.providerNew,
    required this.onOpenFilter,
  });

  @override
  State<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<HomeFeed> {
  bool? _configured;
  late Future<List<DiscoveryEntry>> _top;
  late Future<List<DiscoveryEntry>> _trendingDay;
  late Future<List<DiscoveryEntry>> _topRated;
  late Future<List<DiscoveryEntry>> _upcoming;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final ok = await TmdbService.instance.isConfigured;
    if (!mounted) return;
    if (ok) {
      _top = DiscoveryService.trendingWeek(widget.isTv);
      _trendingDay = DiscoveryService.trendingDay(widget.isTv);
      _topRated = DiscoveryService.topRated(widget.isTv);
      _upcoming = DiscoveryService.upcoming(widget.isTv);
    }
    setState(() => _configured = ok);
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
              for (final item in (snap.data ?? const <ContentItem>[]).take(25))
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

        DiscoveryRow(
          title: 'Sagas',
          icon: Icons.collections_bookmark,
          height: 140,
          onSeeAll: () => widget.onOpenFilter('__sagas__'),
          children: [for (final s in sagas) SagaTile(saga: s)],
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
          children: [for (final a in awards) AwardTile(award: a)],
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
      child: ListTile(
        leading: const Icon(Icons.movie_filter, size: 36),
        title: const Text('Top 10, tendances, sagas et studios'),
        subtitle: const Text('Ajoute ta clé TMDB gratuite pour activer tout l\'accueil.'),
        trailing: FilledButton(
          onPressed: () async {
            if (await showTmdbKeyDialog(context)) onConfigured();
          },
          child: const Text('Ajouter'),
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

  @override
  void initState() {
    super.initState();
    _release = DiscoveryService.saga(widget.saga);
  }

  @override
  Widget build(BuildContext context) {
    final hasChrono = widget.saga.chronology.isNotEmpty;
    final future = _chrono
        ? (_chronoFuture ??= DiscoveryService.saga(widget.saga, chronological: true))
        : _release;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.saga.name),
        bottom: hasChrono
            ? PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.calendar_month),
                        label: Text('Ordre de sortie'),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.timeline),
                        label: Text("Ordre chronologique de l'histoire"),
                      ),
                    ],
                    selected: {_chrono},
                    onSelectionChanged: (v) => setState(() => _chrono = v.first),
                  ),
                ),
              )
            : null,
      ),
      body: Column(
        children: [
          SagaHeader(saga: widget.saga, entries: future),
          Expanded(child: DiscoveryGrid(key: ValueKey(_chrono), future: future)),
        ],
      ),
    );
  }
}

/// En-tête d'une saga : image, logo, présentation et nombre de films.
class SagaHeader extends StatelessWidget {
  final SagaDef saga;
  final Future<List<DiscoveryEntry>> entries;
  const SagaHeader({super.key, required this.saga, required this.entries});

  Future<String?> _overview() async {
    if (saga.description != null) return saga.description;
    if (saga.collectionQuery != null) {
      return TmdbService.instance.collectionOverview(saga.collectionQuery!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.of(context).size.height * 0.28).clamp(180.0, 300.0);
    return SizedBox(
      height: height,
      child: FutureBuilder<({String? backdrop, String? logo})>(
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
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xF0000000), Color(0x99000000), Color(0x22000000)],
                  stops: [0.0, 0.55, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (art.data?.logo != null)
                        SizedBox(
                          height: height * 0.32,
                          child: CachedNetworkImage(imageUrl: art.data!.logo!, fit: BoxFit.contain, alignment: Alignment.centerLeft),
                        )
                      else
                        Text(
                          saga.name,
                          style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900),
                        ),
                      const SizedBox(height: 10),
                      FutureBuilder<List<DiscoveryEntry>>(
                        future: entries,
                        builder: (context, snap) {
                          final all = snap.data;
                          if (all == null) return const SizedBox.shrink();
                          final ok = all.where((e) => e.available).length;
                          return Text(
                            '${all.length} ${saga.isTv ? 'séries' : 'films'} · $ok dans ton abonnement',
                            style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<String?>(
                        future: _overview(),
                        builder: (context, snap) => snap.data == null
                            ? const SizedBox.shrink()
                            : Text(
                                snap.data!,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, height: 1.4),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
