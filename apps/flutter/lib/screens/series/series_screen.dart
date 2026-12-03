import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/utils/image_utils.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:ui' show ImageFilter;
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/widgets/connections_dialogs.dart';
import 'package:another_iptv_player/services/tvmaze_service.dart';
import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/screens/discovery/discovery_widgets.dart';
import 'package:another_iptv_player/widgets/favorite_list_buttons.dart';
import 'package:another_iptv_player/utils/get_playlist_type.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:another_iptv_player/widgets/kids_guard.dart';
import 'package:another_iptv_player/utils/rating_utils.dart';
import 'package:flutter/material.dart';
import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/api_configuration_model.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/repositories/iptv_repository.dart';
import 'package:another_iptv_player/l10n/localization_extension.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:another_iptv_player/services/watch_history_service.dart';
import '../../../controllers/favorites_controller.dart';
import 'episode_screen.dart';

class SeriesScreen extends StatefulWidget {
  final ContentItem contentItem;

  const SeriesScreen({super.key, required this.contentItem});

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  late IptvRepository _repository;
  late FavoritesController _favoritesController;
  late WatchHistoryService _watchHistoryService;

  SeriesInfosData? seriesInfo;
  List<SeasonsData> seasons = [];
  List<EpisodesData> episodes = [];
  bool isLoading = true;
  String? error;
  bool _isFavorite = false;

  // Last opened episode for this series (for Continue Watching button)
  EpisodesData? _lastOpenedEpisode;

  // Versions de la série (FHD, SD, MULTI...).
  List<ContentItem> _versions = [];

  Future<void> _loadVersions() async {
    final byId = <String, ContentItem>{
      for (final v in widget.contentItem.variants) v.id: v,
    };
    try {
      if (isXtreamCode) {
        for (final v in await CatalogIndex.seriesVersions(widget.contentItem.name)) {
          byId.putIfAbsent(v.id, () => v);
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _versions = ContentGrouping.sortVersions(byId.values.toList()));
  }

  void _openVersion(ContentItem v) {
    if (v.id == widget.contentItem.id) return;
    v.variants = _versions;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => SeriesScreen(contentItem: v)),
    );
  }

  Widget _buildVersionsSection() {
    if (_versions.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choisir la version (${_versions.length})',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _versions.map((v) {
              var label = TitleNormalizer.parse(v.name).versionLabel;
              if (label.isEmpty) label = 'Standard';
              return Tooltip(
                message: v.name,
                child: ChoiceChip(
                  label: Text(label),
                  selected: v.id == widget.contentItem.id,
                  onSelected: (_) => _openVersion(v),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadVersions();
    _initializeRepository();
    _favoritesController = FavoritesController();
    _watchHistoryService = WatchHistoryService();
    _loadSeriesDetails();
    _checkFavoriteStatus();
    _loadShowArt();
  }

  void _initializeRepository() {
    _repository = IptvRepository(
      ApiConfig(
        baseUrl: AppState.currentPlaylist!.url!,
        username: AppState.currentPlaylist!.username!,
        password: AppState.currentPlaylist!.password!,
      ),
      AppState.currentPlaylist!.id,
    );
  }

  Future<void> _loadSeriesDetails() async {
    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      final seriesId = widget.contentItem.id;

      final seriesResponse = await _repository.getSeriesInfo(seriesId);

      if (seriesResponse != null) {
        setState(() {
          seriesInfo = seriesResponse.seriesInfo;
          seasons = seriesResponse.seasons;
          episodes = seriesResponse.episodes;
          isLoading = false;
        });

        // After episodes are loaded, fetch last opened episode from history
        await _loadLastOpenedEpisodeFromHistory();
      } else {
        setState(() {
          error = context.loc.preparing_series_exception_1;
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        error = context.loc.preparing_series_exception_2(e.toString());
        isLoading = false;
      });
    }
  }

  Future<void> _loadLastOpenedEpisodeFromHistory() async {
    if (episodes.isEmpty) return;

    final playlistId = AppState.currentPlaylist!.id;

    // Get all series-type history entries for this playlist
    final allSeriesHistory = await _watchHistoryService
        .getWatchHistoryByContentType(ContentType.series, playlistId);

    if (!mounted || allSeriesHistory.isEmpty) return;

    // Build a map episodeId -> EpisodesData for fast lookup
    final Map<String, EpisodesData> byId = {
      for (final ep in episodes) ep.episodeId.toString(): ep,
    };

    // Find the most recent history entry whose streamId is one of this series' episode ids
    EpisodesData? matched;
    for (final history in allSeriesHistory) {
      final ep = byId[history.streamId];
      if (ep != null) {
        matched = ep;
        break;
      }
    }

    if (matched != null && mounted) {
      setState(() {
        _lastOpenedEpisode = matched;
      });
    }
  }

  Future<void> _checkFavoriteStatus() async {
    final isFavorite = await _favoritesController.isFavoriteItem(
      widget.contentItem,
    );

    if (mounted) {
      setState(() {
        _isFavorite = isFavorite;
      });
    }
  }

  Future<void> _toggleFavorite() async {
    final result = await _favoritesController.toggleFavorite(widget.contentItem);
    if (mounted) {
      setState(() {
        _isFavorite = result;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result ? context.loc.added_to_favorites : context.loc.removed_from_favorites,
          ),
        ),
      );
    }
  }

  // Centralized navigation for episodes (used by list + Continue button)
  void _openEpisodeFromSeries(EpisodesData episode) {
    // Update in-memory last opened so button text updates immediately
    setState(() {
      _lastOpenedEpisode = episode;
    });

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EpisodeScreen(
          seriesInfo: seriesInfo,
          seasons: seasons,
          episodes: episodes,
          contentItem: ContentItem(
            episode.episodeId,
            episode.title,
            episode.movieImage ?? "",
            ContentType.series,
            containerExtension: episode.containerExtension,
            season: episode.season,
          ),
        ),
      ),
    );
  }

  // ---- Images HD et infos TMDB / Fanart.tv ----------------------------
  TmdbItem? _show;
  String? _hdBackdrop;
  String? _logo;
  bool _overviewOpen = false;

  Future<void> _loadShowArt() async {
    final p = TitleNormalizer.parse(widget.contentItem.name);
    final show = await TmdbService.instance.searchItem(p.title, isTv: true, year: p.year);
    if (!mounted || show == null) return;
    setState(() => _show = show);
    final results = await Future.wait([
      TmdbService.instance.bestBackdrop(show.id, isTv: true, fallback: show.backdropUrl),
      TmdbService.instance.titleLogo(show.id, isTv: true),
    ]);
    if (!mounted) return;
    setState(() {
      _hdBackdrop = results[0];
      _logo = results[1];
    });
  }

  String? get _providerBackdrop {
    final api = seriesInfo?.backdropPath;
    if (api != null && api.isNotEmpty) return api;
    final list = widget.contentItem.seriesStream?.backdropPath;
    if (list != null && list.isNotEmpty) return list.first;
    return null;
  }

  String? get _posterUrl {
    final c = seriesInfo?.cover ?? widget.contentItem.seriesStream?.cover;
    if (c != null && c.isNotEmpty) return c;
    return _show?.posterUrl ?? (widget.contentItem.imagePath.isNotEmpty ? widget.contentItem.imagePath : null);
  }

  /// Fond plein écran : Fanart.tv HD, sinon TMDB, sinon fournisseur.
  Widget _buildHeroBackdrop() {
    final url = _hdBackdrop ?? _show?.backdropUrl ?? _providerBackdrop;
    final blurred = url == null;
    final img = url ?? _posterUrl;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (img == null)
          const ColoredBox(color: Colors.black)
        else
          KidsGuard(
            item: widget.contentItem,
            showEye: false,
            child: blurred
                ? ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: CachedNetworkImage(imageUrl: img, fit: BoxFit.cover),
                  )
                : AdaptiveBackdrop(url: img, verticalAlign: -0.4),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xF0000000), Color(0xB3000000), Color(0x22000000)],
              stops: [0.0, 0.5, 1.0],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withOpacity(0.25),
                Colors.transparent,
                Theme.of(context).scaffoldBackgroundColor.withOpacity(0.85),
                Theme.of(context).scaffoldBackgroundColor,
              ],
              stops: const [0.0, 0.3, 0.75, 1.0],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroPoster(double height) {
    final url = _posterUrl;
    if (url == null) return const SizedBox.shrink();
    return Container(
      height: height,
      width: height * 0.66,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: KidsGuard(
          item: widget.contentItem,
          compact: false,
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => Container(
              color: Colors.grey.shade900,
              child: const Icon(Icons.tv, size: 50, color: Colors.grey),
            ),
          ),
        ),
      ),
    );
  }

  /// Titre (logo HD si possible), infos, boutons, calendrier, résumé.
  Widget _buildHeader(bool centered) {
    final align = centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final title = seriesInfo?.name ?? _show?.title ?? TitleNormalizer.parse(widget.contentItem.name).title;
    final year = (seriesInfo?.releaseDate ?? '').length >= 4 ? seriesInfo!.releaseDate!.substring(0, 4) : _show?.year;
    final genre = seriesInfo?.genre ?? widget.contentItem.seriesStream?.genre;
    final nbSeasons = seasons.where((s) => episodes.any((e) => e.season == s.seasonNumber)).length;
    final plot = (seriesInfo?.plot?.isNotEmpty == true)
        ? seriesInfo!.plot!
        : (widget.contentItem.seriesStream?.plot?.isNotEmpty == true)
            ? widget.contentItem.seriesStream!.plot!
            : _show?.overview;
    final rating = providerRating(widget.contentItem);
    final meta = <String>[
      if (year != null) year,
      if (nbSeasons > 0) '$nbSeasons saison${nbSeasons > 1 ? 's' : ''}',
      if (genre != null && genre.isNotEmpty) genre,
    ];
    return Column(
      crossAxisAlignment: align,
      children: [
        if (_logo != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 130, maxWidth: 520),
            child: CachedNetworkImage(
              imageUrl: _logo!,
              fit: BoxFit.contain,
              alignment: centered ? Alignment.center : Alignment.centerLeft,
              errorWidget: (_, __, ___) => _titleText(title, centered),
            ),
          )
        else
          _titleText(title, centered),
        const SizedBox(height: 14),
        Wrap(
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            if (rating != null)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.star_rounded, color: Colors.amber.shade500, size: 24),
                const SizedBox(width: 4),
                Text('${formatRating(rating)}/10',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
              ]),
            for (final m in meta)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(m, style: const TextStyle(color: Colors.white, fontSize: 13)),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            if (_lastOpenedEpisode != null) _buildContinueWatchingButton(),
            OutlinedButton.icon(
              onPressed: _openTrailer,
              icon: const Icon(Icons.smart_display_outlined),
              label: const Text('Bande-annonce'),
            ),
            FavoriteListButtons(item: widget.contentItem),
            TraktWatchlistButton(isTv: true, tmdbId: () async => _show?.id),
            IconButton.filledTonal(
              tooltip: 'Favori',
              onPressed: _toggleFavorite,
              icon: Icon(_isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: _isFavorite ? Colors.redAccent : null),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _buildEpisodeCalendar(),
        _buildVersionsSection(),
        if (plot != null && plot.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Text(
              plot.trim(),
              textAlign: centered ? TextAlign.center : TextAlign.start,
              maxLines: _overviewOpen ? null : 4,
              overflow: _overviewOpen ? null : TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, height: 1.5, fontSize: 15.5),
            ),
          ),
          if (plot.length > 260)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white70, padding: EdgeInsets.zero),
              onPressed: () => setState(() => _overviewOpen = !_overviewOpen),
              child: Text(_overviewOpen ? 'Réduire' : 'Lire la suite'),
            ),
        ],
      ],
    );
  }

  Widget _titleText(String title, bool centered) => Text(
        title,
        textAlign: centered ? TextAlign.center : TextAlign.start,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          shadows: const [Shadow(blurRadius: 10, color: Colors.black54, offset: Offset(0, 2))],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.black.withOpacity(0.5), shape: BoxShape.circle),
          child: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        actions: const [KidsModeButton(onDarkBackground: true)],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildHeroBackdrop(),
          LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth > 700;
              final ultra = c.maxWidth > 2200;
              final top = MediaQuery.of(context).padding.top + kToolbarHeight + 20;
              return SingleChildScrollView(
                padding: EdgeInsets.only(
                  top: wide ? top : top + 40,
                  bottom: 60,
                  left: ultra ? c.maxWidth * 0.06 : 16,
                  right: 16,
                ),
                child: Align(
                  alignment: ultra ? Alignment.topLeft : Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: ultra ? 1500 : 1100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeroPoster(c.maxWidth > 1400 ? 450 : 380),
                              const SizedBox(width: 32),
                              Expanded(child: _buildHeader(false)),
                            ],
                          )
                        else
                          Column(
                            children: [
                              _buildHeroPoster(260),
                              const SizedBox(height: 20),
                              _buildHeader(true),
                            ],
                          ),
                        const SizedBox(height: 28),
                        _buildBody(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(context.loc.preparing_series),
          ],
        ),
      );
    }

    if (error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red.shade400),
            const SizedBox(height: 16),
            Text(
              error!,
              style: TextStyle(fontSize: 16, color: Colors.red.shade600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadSeriesDetails,
              child: Text(context.loc.try_again),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSeasonsSection(),
        const SizedBox(height: 24),
        _buildSeriesDetails(),
        const SizedBox(height: 24),
        _buildSimilarSection(),
        const SizedBox(height: 40),
      ],
    );
  }

  Future<List<DiscoveryEntry>>? _similarFuture;
  Future<TvShowInfo?>? _tvInfo;

  /// Prochain / dernier épisode (TVmaze).
  Widget _buildEpisodeCalendar() {
    _tvInfo ??= TvmazeService.show(widget.contentItem.name);
    String date(DateTime? d) => d == null
        ? '?'
        : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return FutureBuilder<TvShowInfo?>(
      future: _tvInfo,
      builder: (context, snap) {
        final info = snap.data;
        if (info == null || (info.next == null && info.previous == null)) return const SizedBox.shrink();
        final lines = <(IconData, Color, String)>[
          if (info.hasNewEpisode())
            (Icons.fiber_new, const Color(0xFFE50914),
                'Nouvel épisode : ${info.previous!.code}${info.previous!.name != null ? ' « ${info.previous!.name} »' : ''} sorti le ${date(info.previous!.airdate)}'),
          if (info.next != null)
            (Icons.event, Colors.lightBlueAccent,
                'Prochain épisode : ${info.next!.code}${info.next!.name != null ? ' « ${info.next!.name} »' : ''} le ${date(info.next!.airdate)}')
          else if (info.status == 'Ended')
            (Icons.flag, Colors.grey, 'Série terminée')
          else if (!info.hasNewEpisode() && info.previous != null)
            (Icons.history, Colors.grey, 'Dernier épisode : ${info.previous!.code} le ${date(info.previous!.airdate)}'),
        ];
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(l.$1, color: l.$2, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(l.$3, style: const TextStyle(fontWeight: FontWeight.w600))),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// « Dans le même style » : séries proches, présentes dans l'abonnement.
  Widget _buildSimilarSection() {
    final parsed = TitleNormalizer.parse(widget.contentItem.name);
    _similarFuture ??= DiscoveryService.similarByTitle(parsed.title, isTv: true, year: parsed.year);
    return FutureBuilder<List<DiscoveryEntry>>(
      future: _similarFuture,
      builder: (context, snap) {
        final entries = snap.data ?? const <DiscoveryEntry>[];
        if (entries.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dans le même style',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 250,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => InfoPosterTile(entry: entries[i], width: 130),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Builds the "Continue: S x Episode y" pill button shown on the series page.
  Widget _buildContinueWatchingButton() {
    final episode = _lastOpenedEpisode!;

    // Convert numbers to strings for the translation
    final seasonNum = episode.season.toString();
    final epNum = episode.episodeNum.toString();

    final label = context.loc.continue_watching_label(seasonNum, epNum);

    // 1. Check if the app is currently in Dark Mode
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 2. Define colors based on the theme
    final backgroundColor = isDark ? Colors.white : Colors.black87;
    final contentColor = isDark ? Colors.black87 : Colors.white;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openEpisodeFromSeries(episode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  )
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              child: Icon(
                Icons.play_arrow_rounded,
                size: 30,
                color: contentColor,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              fit: FlexFit.loose,
              child: Text(
                label,
                style: TextStyle(
                  color: contentColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }



  Widget _buildRatingSection() {
    // Même note que sur l'affiche (sur 10).
    final r = providerRating(widget.contentItem);
    if (r == null) return const SizedBox.shrink();
    return Row(
      children: [
        Icon(Icons.star_rounded, color: Colors.amber.shade500, size: 26),
        const SizedBox(width: 8),
        Text(
          '${formatRating(r)}/10',
          style: TextStyle(
            color: Colors.amber.shade600,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ],
    );
  }

  Widget _buildSeasonsSection() {
    final validSeasons = seasons.where((season) {
      return episodes.any((episode) => episode.season == season.seasonNumber);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Saisons',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),

        // CHECK validSeasons instead of the raw seasons list
        if (validSeasons.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withOpacity(0.2), width: 1),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.grey.shade600),
                const SizedBox(width: 12),
                Text(context.loc.not_found_in_category),
              ],
            ),
          )
        else
          SizedBox(
            height: 240,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              // Use validSeasons count
              itemCount: validSeasons.length,
              itemBuilder: (context, index) {
                // Use the filtered season
                final season = validSeasons[index];
                return _buildSeasonCard(season, index);
              },
            ),
          ),
      ],
    );
  }

  Future<Map<int, String>>? _seasonPosters;

  Widget _buildSeasonCard(SeasonsData season, int index) {
    final count = episodes.where((e) => e.season == season.seasonNumber).length;
    final label = RegExp(r'^\s*\d+\s*$').hasMatch(season.name) || season.name.trim().isEmpty
        ? 'Saison ${season.seasonNumber}'
        : season.name;
    if (_show != null) _seasonPosters ??= TmdbService.instance.seasonPosters(_show!.id);
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showSeasonEpisodes(season),
        child: SizedBox(
          width: 140,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: FutureBuilder<Map<int, String>>(
                    future: _seasonPosters,
                    builder: (context, snap) {
                      final url = snap.data?[season.seasonNumber] ?? _posterUrl;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          if (url != null)
                            CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, memCacheWidth: 300)
                          else
                            Container(color: Colors.white10),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0xDD000000)],
                                stops: [0.55, 1.0],
                              ),
                            ),
                          ),
                          const Center(child: Icon(Icons.play_circle_outline, color: Colors.white70, size: 40)),
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text('$count épisode${count > 1 ? 's' : ''}', style: const TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }


  Future<List<(int, String, String?, String?, int)>>? _castFuture;

  static const _monthsFr = [
    'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
    'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
  ];

  static String? _frenchDate(String? raw) {
    final d = DateTime.tryParse(raw ?? '');
    if (d == null) return raw;
    return '${d.day} ${_monthsFr[d.month - 1]} ${d.year}';
  }

  /// Infos utiles seulement (le résumé, le genre et l'année sont déjà en
  /// haut) + la distribution avec photos.
  Widget _buildSeriesDetails() {
    final first = _frenchDate(seriesInfo?.releaseDate ?? widget.contentItem.seriesStream?.releaseDate);
    final rt = int.tryParse(
      RegExp(r'\d+').firstMatch(seriesInfo?.episodeRunTime ?? widget.contentItem.seriesStream?.episodeRunTime ?? '')?.group(0) ?? '',
    );
    final castText = seriesInfo?.cast ?? widget.contentItem.seriesStream?.cast;
    if (_show != null) _castFuture ??= TmdbService.instance.castOf(_show!.id, isTv: true);

    Widget info(IconData icon, String label, String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: Colors.white70),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ],
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (first != null && first.isNotEmpty) info(Icons.event, 'Première diffusion', first),
            if (rt != null && rt > 0) info(Icons.schedule, 'Durée d\'un épisode', '$rt min'),
            FutureBuilder<TvShowInfo?>(
              future: _tvInfo,
              builder: (context, snap) {
                final st = snap.data?.status;
                if (st == null) return const SizedBox.shrink();
                final fr = switch (st) {
                  'Running' => 'En cours',
                  'Ended' => 'Terminée',
                  'To Be Determined' => 'En attente',
                  'In Development' => 'En préparation',
                  _ => st,
                };
                return info(Icons.live_tv, 'Statut', fr);
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        FutureBuilder<List<(int, String, String?, String?, int)>>(
          future: _castFuture,
          builder: (context, snap) {
            final cast = snap.data ?? const [];
            if (cast.isEmpty) {
              if (castText == null || castText.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Distribution', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(castText, style: const TextStyle(height: 1.5)),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Distribution', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 170,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: cast.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (context, i) {
                      final c = cast[i];
                      return SizedBox(
                        width: 104,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ActorFilmographyScreen(personId: c.$1, name: c.$2, photoUrl: c.$3),
                            ),
                          ),
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 44,
                                backgroundColor: Colors.white12,
                                backgroundImage: c.$3 != null ? CachedNetworkImageProvider(c.$3!) : null,
                                child: c.$3 == null ? const Icon(Icons.person, size: 36) : null,
                              ),
                              const SizedBox(height: 8),
                              Text(c.$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              if (c.$4 != null)
                                Text(c.$4!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// Bande-annonce : celle du fournisseur, sinon une recherche YouTube en VF.
  Future<void> _openTrailer() async {
    final key = seriesInfo?.youtubeTrailer;
    final p = TitleNormalizer.parse(widget.contentItem.name);
    final url = (key != null && key.isNotEmpty)
        ? 'https://www.youtube.com/watch?v=$key'
        : 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${p.title} bande annonce VF')}';
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void _showSeasonEpisodes(SeasonsData season) async {
        // FIX: Calculate the real count by filtering the full episodes list
    // matching the current season number.
    final int realEpisodeCount = episodes
        .where((e) => e.season == season.seasonNumber)
        .length;

    // NEW WAY (Only trust what we actually have)
    final String displayCount = realEpisodeCount.toString();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        builder: (context, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  height: 4,
                  width: 40,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          season.name,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Text(
                        context.loc.episode_count(displayCount),
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      // Use the already-loaded, known-good in-memory list
                      // instead of re-querying the repository/cache, which
                      // was returning empty for some providers.
                      final seasonEpisodes = episodes
                          .where((e) => e.season == season.seasonNumber)
                          .toList();

                      if (seasonEpisodes.isEmpty) {
                        return Center(
                          child: Text(context.loc.not_found_in_category),
                        );
                      }

                      return ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: seasonEpisodes.length,
                        itemBuilder: (context, index) {
                          final episode = seasonEpisodes[index];
                          return _buildEpisodeCard(episode);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEpisodeCard(EpisodesData episode) {
    bool isRecent = false;

    // --- FIX: Smart Date Logic ---
    // 1. Try 'added' date first (Server Upload Date)
    String? dateStr = episode.added;

    // 2. Fallback to 'releasedate' if 'added' is missing
    if (dateStr == null || dateStr.isEmpty) {
      dateStr = episode.releasedate;
    }

    // 3. Parse the date
    if (dateStr != null && dateStr.isNotEmpty) {
      try {
        DateTime? checkDate;
        // Handle Unix Timestamp (digits only)
        if (RegExp(r'^\d+$').hasMatch(dateStr)) {
          int? timestamp = int.tryParse(dateStr);
          if (timestamp != null) {
            // Convert seconds to milliseconds if needed
            if (dateStr.length <= 10) timestamp *= 1000;
            checkDate = DateTime.fromMillisecondsSinceEpoch(timestamp);
          }
        } else {
          // Handle Standard Date String
          checkDate = DateTime.tryParse(dateStr);
        }

        // 4. Calculate if Recent (New)
        if (checkDate != null) {
          final diff = DateTime.now().difference(checkDate).inDays;
          // New if added in the last 15 days
          isRecent = diff >= -2 && diff <= 15;
        }
      } catch (e) {}
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isRecent
            ? Colors.green.withOpacity(0.1)
            : Colors.grey.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withOpacity(0.2), width: 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.pop(context);
          _openEpisodeFromSeries(episode);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Theme.of(context).primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child:
                episode.movieImage != null && episode.movieImage!.isNotEmpty
                    ? ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    episode.movieImage!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Center(
                        child: Text(
                          '${episode.episodeNum}',
                          style: TextStyle(
                            color: Theme.of(context).primaryColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      );
                    },
                  ),
                )
                    : Center(
                  child: Text(
                    '${episode.episodeNum}',
                    style: TextStyle(
                      color: Theme.of(context).primaryColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            episode.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (isRecent)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child:  Text(
                              context.loc.new_ep,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (episode.duration != null &&
                        episode.duration!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.loc.duration(episode.duration!),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                    if (episode.plot != null && episode.plot!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        episode.plot!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (episode.rating != null && episode.rating! > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star, color: Colors.amber, size: 12),
                          const SizedBox(width: 2),
                          Text(
                            episode.rating!.toStringAsFixed(1),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.amber.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Icon(
                    Icons.play_circle_outline,
                    color: Theme.of(context).primaryColor,
                    size: 24,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCoverImage() {
    final apiCover = seriesInfo?.cover;
    final apiBackdrop = seriesInfo?.backdropPath;

    final hasBackdrop =
        (apiBackdrop?.isNotEmpty == true) ||
            (widget.contentItem.seriesStream?.backdropPath?.isNotEmpty == true);
    final hasCover =
        (apiCover?.isNotEmpty == true) ||
            (widget.contentItem.seriesStream?.cover?.isNotEmpty == true);

    if (hasBackdrop || hasCover) {
      String? imageUrl;

      if (apiBackdrop?.isNotEmpty == true) {
        imageUrl = apiBackdrop;
      } else if (apiCover?.isNotEmpty == true) {
        imageUrl = apiCover;
      } else if (widget.contentItem.seriesStream?.backdropPath?.isNotEmpty ==
          true) {
        imageUrl = widget.contentItem.seriesStream!.backdropPath?[0];
      } else if (widget.contentItem.seriesStream?.cover?.isNotEmpty == true) {
        imageUrl = widget.contentItem.seriesStream!.cover;
      }

      if (imageUrl != null) {
        return Image.network(
          imageUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;

            return Container(
              color: Colors.grey.withOpacity(0.2),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: loadingProgress.expectedTotalBytes != null
                          ? loadingProgress.cumulativeBytesLoaded /
                          loadingProgress.expectedTotalBytes!
                          : null,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Görsel yükleniyor...',
                      // Bu string için de localization ekleyebiliriz
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return _buildPlaceholder();
          },
        );
      }
    }

    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    return Container(
      color: Colors.grey.withOpacity(0.2),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.tv, size: 64, color: Colors.grey.shade500),
            ),
            const SizedBox(height: 16),
            Text(
              'Görsel Bulunamadı',
              // Bu string için de localization ekleyebiliriz
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              seriesInfo?.name ?? widget.contentItem.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade700,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailCard({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withOpacity(0.2), width: 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: Colors.blue),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrailerCard() {
    final String? _trailerKey = seriesInfo?.youtubeTrailer;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        String urlString;
        if (_trailerKey != null && _trailerKey.isNotEmpty) {
          urlString = "https://www.youtube.com/watch?v=$_trailerKey";
        } else {
          final trailerText = context.loc.trailer;
          final languageCode = Localizations.localeOf(context).languageCode;
          final query = Uri.encodeQueryComponent("${widget.contentItem.name} $trailerText $languageCode");
          urlString = "https://www.youtube.com/results?search_query=$query";
        }

        final Uri url = Uri.parse(urlString);
        try {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } catch (e) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.loc.error_occurred_title)),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.withOpacity(0.2), width: 1),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.ondemand_video, size: 20, color: Colors.red),
            ),
            const SizedBox(width: 16),
            Text(
              context.loc.trailer,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}