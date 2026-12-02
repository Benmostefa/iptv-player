import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:another_iptv_player/screens/discovery/home_feed.dart';
import 'package:another_iptv_player/services/kids_mode.dart';
import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/category_view_model.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:another_iptv_player/utils/responsive_helper.dart';
import 'package:another_iptv_player/widgets/content_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Page Films / Séries : une barre de filtres cliquables en haut
/// (Tous, Nouveautés, puis chaque catégorie), qui défile avec la molette,
/// et la grille des affiches en dessous.
class ContentBrowser extends StatefulWidget {
  final List<CategoryViewModel> categories;
  final ContentType contentType;

  const ContentBrowser({
    super.key,
    required this.categories,
    required this.contentType,
  });

  @override
  State<ContentBrowser> createState() => _ContentBrowserState();
}

class _Filter {
  final String id;
  final String label;
  final IconData? icon;
  const _Filter(this.id, this.label, [this.icon]);
}

class _ContentBrowserState extends State<ContentBrowser> {
  static const _home = '__home__';
  static const _all = '__all__';
  static const _new = '__new__';
  static const _sagas = '__sagas__';
  static const _studios = '__studios__';
  static const _directors = '__directors__';
  static const _awards = '__awards__';
  static const _upcoming = '__upcoming__';
  static const _specials = {_home, _sagas, _studios, _directors, _awards, _upcoming};
  static const _year = '__year__';
  static const _4k = '__4k__';
  static const _kids = '__kids__';
  static const _anim = '__anim__';

  /// Afficher la deuxième rangée de filtres ("Plus").
  bool _showMore = false;
  final _moreScroll = ScrollController();
  static const _newCount = 300;

  final _chipScroll = ScrollController();
  final _gridScroll = ScrollController();

  String _selected = _home;
  bool _loading = true;

  /// Tous les éléments, du plus récent au plus ancien.
  List<ContentItem> _allItems = [];
  final Map<String, Future<List<ContentItem>>> _cache = {};

  bool get _isTv => widget.contentType == ContentType.series;

  int get _thisYear => DateTime.now().year;

  /// Filtres principaux (toujours visibles).
  List<_Filter> get _primary => [
        const _Filter(_home, 'Accueil', Icons.home),
        _Filter(_year, 'Nouveautés $_thisYear', Icons.fiber_new),
        const _Filter(_4k, '4K', Icons.four_k),
        _Filter(_kids, _isTv ? 'Séries pour enfants' : 'Films pour enfants', Icons.child_care),
        const _Filter(_anim, 'Animation', Icons.animation),
      ];

  /// Filtres supplémentaires (bouton "Plus").
  List<_Filter> get _secondary => [
        const _Filter(_all, 'Tous', Icons.apps),
        const _Filter(_new, 'Ajouts récents', Icons.schedule),
        const _Filter(_sagas, 'Sagas', Icons.collections_bookmark),
        _Filter(_studios, _isTv ? 'Plateformes' : 'Studios', Icons.business),
        _Filter(_directors, _isTv ? 'Créateurs' : 'Réalisateurs', Icons.videocam),
        const _Filter(_awards, 'Récompenses', Icons.emoji_events),
        _Filter(_upcoming, _isTv ? 'En cours' : 'Bientôt', Icons.upcoming),
        for (final c in widget.categories)
          _Filter(c.category.categoryId, c.category.categoryName),
      ];

  @override
  void initState() {
    super.initState();
    for (final c in widget.categories) {
      KidsMode.registerCategory(c.category.categoryId, c.category.categoryName);
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant ContentBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categories.length != widget.categories.length) {
      _cache.clear();
      _load();
    }
  }

  @override
  void dispose() {
    _chipScroll.dispose();
    _moreScroll.dispose();
    _gridScroll.dispose();
    super.dispose();
  }

  static int _idNum(String id) => int.tryParse(id) ?? 0;

  Future<void> _load() async {
    final playlistId = AppState.currentPlaylist?.id;
    if (playlistId == null) return;
    final db = getIt<AppDatabase>();
    final visible = widget.categories.map((c) => c.category.categoryId).toSet();

    List<ContentItem> items;
    if (widget.contentType == ContentType.vod) {
      final movies = [...await db.getVodStreamsByPlaylistId(playlistId)];
      movies.removeWhere((m) => !visible.contains(m.categoryId));
      // Sur les serveurs Xtream, un numéro plus grand = ajouté plus récemment.
      movies.sort((a, b) => _idNum(b.streamId).compareTo(_idNum(a.streamId)));
      items = movies.map(CatalogIndex.movieToItem).toList();
    } else {
      final series = [...await db.getSeriesStreamsByPlaylistId(playlistId)];
      series.removeWhere((s) => !visible.contains(s.categoryId));
      series.sort((a, b) {
        final la = int.tryParse(a.lastModified ?? '') ?? _idNum(a.seriesId);
        final lb = int.tryParse(b.lastModified ?? '') ?? _idNum(b.seriesId);
        return lb.compareTo(la);
      });
      items = series.map(CatalogIndex.seriesToItem).toList();
    }

    if (!mounted) return;
    setState(() {
      _allItems = items;
      _cache.clear();
      _loading = false;
    });
  }

  String? _categoryOf(ContentItem item) => widget.contentType == ContentType.vod
      ? item.vodStream?.categoryId
      : item.seriesStream?.categoryId;

  Future<List<ContentItem>> _itemsFor(String filter) =>
      _cache[filter] ??= _computeItems(filter);

  static final _kidsWords = RegExp(
    r'enfant|kids|jeunesse|famille|family|junior|disney|pixar|dessin|cartoon',
    caseSensitive: false,
  );
  static final _animWords = RegExp(r'anim|cartoon|dessin', caseSensitive: false);

  /// Contenus des catégories du fournisseur dont le nom correspond.
  List<ContentItem> _fromCategories(RegExp words) {
    final ids = {
      for (final c in widget.categories)
        if (words.hasMatch(c.category.categoryName)) c.category.categoryId,
    };
    return _allItems.where((i) => ids.contains(_categoryOf(i))).toList();
  }

  Future<List<ContentItem>> _computeItems(String filter) async {
    List<ContentItem> raw;
    if (filter == _all) {
      raw = _allItems;
    } else if (filter == _new) {
      raw = _allItems.take(_newCount * 2).toList();
    } else if (filter == _year) {
      final y = '$_thisYear';
      raw = _allItems.where((i) => TitleNormalizer.parse(i.name).year == y).toList();
      if (raw.isEmpty) {
        final prev = '${_thisYear - 1}';
        raw = _allItems.where((i) => TitleNormalizer.parse(i.name).year == prev).toList();
      }
    } else if (filter == _4k) {
      raw = _allItems.where((i) => TitleNormalizer.parse(i.name).qualityRank >= 4).toList();
    } else if (filter == _kids || filter == _anim) {
      // Listes TMDB (famille / animation) + catégories du fournisseur.
      final fromTmdb = await DiscoveryService.genre(
        isTv: _isTv,
        kids: filter == _kids,
      );
      final seen = <String>{};
      raw = [];
      for (final i in [
        ...fromTmdb,
        ..._fromCategories(filter == _kids ? _kidsWords : _animWords),
      ]) {
        if (seen.add(i.id)) raw.add(i);
      }
    } else {
      raw = _allItems.where((i) => _categoryOf(i) == filter).toList();
    }

    var result = raw;
    if (raw.isNotEmpty) {
      // Une seule affiche par film / série (calcul en arrière-plan).
      final keys = await compute(
        ContentGrouping.groupKeysFor,
        raw.map((i) => i.name).toList(),
      );
      result = ContentGrouping.groupByKeys(raw, keys);
    }
    if (filter == _new && result.length > _newCount) {
      result = result.take(_newCount).toList();
    }
    return result;
  }

  void _select(String id) {
    if (id == _selected) return;
    setState(() => _selected = id);
    if (_gridScroll.hasClients) _gridScroll.jumpTo(0);
  }

  /// La molette (verticale) fait défiler la barre horizontalement.
  void _onWheel(PointerSignalEvent event) {
    if (event is PointerScrollEvent && _chipScroll.hasClients) {
      final delta = event.scrollDelta.dy != 0
          ? event.scrollDelta.dy
          : event.scrollDelta.dx;
      final pos = _chipScroll.position;
      _chipScroll.jumpTo(
        (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildFilterBar(context),
        const Divider(height: 1),
        Expanded(
          child: _specials.contains(_selected)
              ? _buildSpecial()
              : _loading
              ? const Center(child: CircularProgressIndicator())
              : FutureBuilder<List<ContentItem>>(
                  key: ValueKey(_selected),
                  future: _itemsFor(_selected),
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return _buildGrid(context, snap.data!);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSpecial() {
    switch (_selected) {
      case _home:
        return HomeFeed(
          key: ValueKey('home_${widget.contentType.name}_$_loading'),
          isTv: _isTv,
          providerNew: _loading ? Future.value(const <ContentItem>[]) : _itemsFor(_new),
          onOpenFilter: _select,
          providerCategories: [
            for (final c in widget.categories)
              (c.category.categoryId, c.category.categoryName, c.contentItems.length),
          ],
        );
      case _sagas:
        return SagasPage(isTv: _isTv);
      case _studios:
        return StudiosPage(isTv: _isTv);
      case _directors:
        return DirectorsPage(isTv: _isTv);
      case _awards:
        return AwardsPage(isTv: _isTv);
      case _upcoming:
        return UpcomingPage(isTv: _isTv);
    }
    return const SizedBox.shrink();
  }

  Widget _chip(BuildContext context, _Filter f) {
    final scheme = Theme.of(context).colorScheme;
    final selected = f.id == _selected;
    return Material(
      color: selected ? scheme.primary : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _select(f.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (f.icon != null) ...[
                Icon(
                  f.icon,
                  size: 18,
                  color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                f.label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipRow(BuildContext context, List<Widget> chips, ScrollController controller) {
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent && controller.hasClients) {
          final d = e.scrollDelta.dy != 0 ? e.scrollDelta.dy : e.scrollDelta.dx;
          final p = controller.position;
          controller.jumpTo((p.pixels + d).clamp(p.minScrollExtent, p.maxScrollExtent));
        }
      },
      child: SizedBox(
        height: 52,
        child: ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: chips.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => chips[i],
        ),
      ),
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = _secondary;
    final selectedInSecondary = secondary.any((f) => f.id == _selected);
    final selectedLabel = selectedInSecondary
        ? secondary.firstWhere((f) => f.id == _selected).label
        : null;
    final open = _showMore;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _chipRow(context, [
          for (final f in _primary) _chip(context, f),
          // Filtre choisi dans "Plus" : reste visible dans la 1re rangée.
          if (selectedLabel != null && !open) _chip(context, _Filter(_selected, selectedLabel, Icons.check)),
          Material(
            color: open ? scheme.secondaryContainer : Colors.transparent,
            shape: StadiumBorder(side: BorderSide(color: scheme.outline)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => setState(() => _showMore = !_showMore),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(open ? Icons.expand_less : Icons.add, size: 18),
                    const SizedBox(width: 4),
                    Text(open ? 'Moins' : 'Plus'),
                  ],
                ),
              ),
            ),
          ),
        ], _chipScroll),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: open
              ? _chipRow(context, [for (final f in secondary) _chip(context, f)], _moreScroll)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _buildGrid(BuildContext context, List<ContentItem> items) {
    if (items.isEmpty) {
      return const Center(
        child: Text('Rien dans cette catégorie.',
            style: TextStyle(color: Colors.grey)),
      );
    }
    return Scrollbar(
      controller: _gridScroll,
      interactive: true,
      child: GridView.builder(
        controller: _gridScroll,
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: ResponsiveHelper.getCrossAxisCount(context),
          childAspectRatio: 0.65,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => ContentCard(
          content: items[i],
          width: 150,
          onTap: () => navigateByContentType(context, items[i]),
        ),
      ),
    );
  }
}
