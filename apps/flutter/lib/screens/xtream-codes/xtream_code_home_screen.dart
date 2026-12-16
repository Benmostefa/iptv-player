import 'package:another_iptv_player/services/event_bus.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:another_iptv_player/screens/live_tv_screen.dart';
import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:another_iptv_player/services/sync_service.dart';
import 'package:another_iptv_player/services/catalog_refresh.dart';
import 'package:another_iptv_player/widgets/inline_search_results.dart';
import 'package:another_iptv_player/screens/profiles_screen.dart';
import 'package:another_iptv_player/services/profile_service.dart';
import 'package:another_iptv_player/widgets/top_nav_bar.dart';
import 'package:another_iptv_player/screens/xtream-codes/xtream_code_data_loader_screen.dart';
import 'package:another_iptv_player/widgets/kids_guard.dart';
import 'package:another_iptv_player/widgets/content_browser.dart';
import 'package:another_iptv_player/widgets/update_dialog.dart';
import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/l10n/localization_extension.dart';
import 'package:another_iptv_player/screens/search_screen.dart';
import 'package:another_iptv_player/services/provider_directory.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:another_iptv_player/controllers/xtream_code_home_controller.dart';
import 'package:another_iptv_player/models/api_configuration_model.dart';
import 'package:another_iptv_player/models/category_view_model.dart';
import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/repositories/iptv_repository.dart';
import 'package:another_iptv_player/screens/category_detail_screen.dart';
import 'package:another_iptv_player/screens/xtream-codes/xtream_code_playlist_settings_screen.dart';
import 'package:another_iptv_player/screens/watch_history_screen.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:another_iptv_player/utils/responsive_helper.dart';
import 'package:another_iptv_player/widgets/category_section.dart';
import '../../models/content_type.dart';

class XtreamCodeHomeScreen extends StatefulWidget {
  final Playlist playlist;

  const XtreamCodeHomeScreen({super.key, required this.playlist});

  @override
  State<XtreamCodeHomeScreen> createState() => _XtreamCodeHomeScreenState();
}

class _XtreamCodeHomeScreenState extends State<XtreamCodeHomeScreen> {
  static bool _liveStarted = false;
  late XtreamCodeHomeController _controller;
  static const double _desktopBreakpoint = 900.0;
  static const double _largeScreenBreakpoint = 1200.0;
  static const double _defaultNavWidth = 80.0;
  static const double _largeNavWidth = 100.0;
  static const double _defaultItemHeight = 60.0;
  static const double _largeItemHeight = 70.0;
  static const double _defaultIconSize = 24.0;
  static const double _largeIconSize = 28.0;
  static const double _defaultFontSize = 10.0;
  static const double _largeFontSize = 11.0;
  int? _hoveredIndex;
  final ScrollController _scrollController = ScrollController();
  AppLifecycleListener? _life;
  StreamSubscription<int>? _remoteTab;

  /// Recherche de la barre du haut (null = fermée).
  String? _search;

  @override
  void initState() {
    super.initState();
    _initializeController();
    checkForUpdatesOnce(context);
    // Téléphone : favoris synchronisés avec le PC / la télé au démarrage
    // et à chaque retour dans l'appli (même Wi-Fi).
    // Catalogue mis à jour puis favoris synchronisés, sans bloquer
    // (fine barre de progression en haut).
    BackgroundTasks.onCatalogUpdated = () => _controller.reload();
    BackgroundTasks.runAtStartup();
    _life = AppLifecycleListener(onResume: SyncService.autoSync);
    SyncService.changed.addListener(_onSynced);
    // Raccourcis de la télécommande du téléphone (Films, Séries, TV, Favoris, Accueil).
    _remoteTab = EventBus().on<int>('remote_tab').listen((i) {
      if (!mounted) return;
      if (i == 1 && TvMode.isTv) {
        if (!LiveTvScreen.isOpen) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const LiveTvScreen()));
        }
        return;
      }
      _controller.onNavigationTap(i);
    });
    // Mémorise le fournisseur (pour le choisir sans retaper le lien).
    if (widget.playlist.url != null) ProviderDirectory.rememberIfNew(widget.playlist.url!);
    // « Qui regarde ? » au lancement, s'il y a plusieurs profils.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ProfileService.load();
      if (!mounted) return;
      if (ProfileService.hasSeveral && !ProfileService.pickedThisLaunch) {
        ProfileService.pickedThisLaunch = true;
        await Navigator.of(context).push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const WhoIsWatchingScreen(atStartup: true),
        ));
      }
      // Télé : la dernière chaîne regardée démarre en plein écran.
      if (mounted && TvMode.isTv && !_liveStarted && await LiveTvScreen.startOnLaunch()) {
        _liveStarted = true;
        if (mounted) {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LiveTvScreen()));
        }
      }
    });
  }

  void _onSynced() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    SyncService.changed.removeListener(_onSynced);
    _remoteTab?.cancel();
    _life?.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _initializeController() {
    final repository = IptvRepository(
      ApiConfig(
        baseUrl: widget.playlist.url!,
        username: widget.playlist.username!,
        password: widget.playlist.password!,
      ),
      widget.playlist.id,
    );
    AppState.xtreamCodeRepository = repository;
    _controller = XtreamCodeHomeController(false);
    // Ouvre directement sur les Films (comme Netflix).
    _controller.onNavigationTap(2);
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _controller,
      child: Consumer<XtreamCodeHomeController>(
        builder: (context, controller, child) =>
            _buildMainContent(context, controller),
      ),
    );
  }

  Widget _buildMainContent(
    BuildContext context,
    XtreamCodeHomeController controller,
  ) {
    if (controller.isLoading) {
      return _buildLoadingScreen(context);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // Barre du haut (Films, Séries, TV, Favoris) sur PC comme sur téléphone.
        // Changer de profil recharge les rangées (historique, favoris...).
        return ValueListenableBuilder<Profile>(
          valueListenable: ProfileService.active,
          builder: (context, profile, _) => KeyedSubtree(
            key: ValueKey('profile-${profile.id}'),
            child: _buildDesktopLayout(context, controller, constraints),
          ),
        );
      },
    );
  }

  Widget _buildLoadingScreen(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(context.loc.loading_playlists),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    XtreamCodeHomeController controller,
  ) {
    return Scaffold(
      body: _buildPageView(controller),
      bottomNavigationBar: _buildBottomNavigationBar(context, controller),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    XtreamCodeHomeController controller,
    BoxConstraints constraints,
  ) {
    // Grand écran : barre en haut (Films, Séries, TV, Favoris ... profil),
    // plus de barre latérale.
    return Scaffold(
      // TV en plein écran : la barre du haut se cache.
      body: ValueListenableBuilder<bool>(
        valueListenable: LiveTvScreen.immersive,
        builder: (context, immersive, _) => Column(
        children: [
          if (!immersive) TopNavBar(
            currentIndex: controller.currentIndex,
            onSelect: (i) {
              // Télé : « TV » ouvre la TV en direct en plein écran.
              if (i == 1 && TvMode.isTv) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const LiveTvScreen()));
                return;
              }
              // Téléphone : la même interface TV, en plein écran paysage.
              if (i == 1 && (Platform.isAndroid || Platform.isIOS)) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneTvPage()));
                return;
              }
              controller.onNavigationTap(i);
            },
            onSearch: () => _navigateToSearch(
              context,
              controller.currentIndex == 1
                  ? ContentType.liveStream
                  : controller.currentIndex == 3
                      ? ContentType.series
                      : ContentType.vod,
            ),
            playlist: widget.playlist,
            searchQuery: _search,
            onSearchChanged: (q) => setState(() => _search = q),
            onRefresh: () => Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => XtreamCodeDataLoaderScreen(
                  playlist: AppState.currentPlaylist ?? widget.playlist,
                  refreshAll: true,
                ),
              ),
              (route) => false,
            ),
            onRenewed: (updated) => Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => XtreamCodeDataLoaderScreen(playlist: updated),
              ),
              (route) => false,
            ),
          ),
          if (!immersive) const _BackgroundBar(),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildPageView(controller),
                // Résultats de la recherche par-dessus la page (la TV continue derrière).
                if (_search != null)
                  Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: InlineSearchResults(query: _search!),
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildPageView(XtreamCodeHomeController controller) {
    return IndexedStack(
      index: controller.currentIndex,
      children: _buildPages(controller),
    );
  }

  List<Widget> _buildPages(XtreamCodeHomeController controller) {
    return [
      WatchHistoryScreen(
        key: ValueKey('watch_history_${controller.currentIndex}_${SyncService.changed.value}'),
        playlistId: widget.playlist.id,
      ),
      // PC : la TV en direct (bouquets, chaînes) sous la barre du haut ;
      // la chaîne ne joue que quand l'onglet est ouvert.
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
        LiveTvScreen(embedded: true, active: controller.currentIndex == 1)
      else
        _buildContentPage(
          controller.liveCategories!,
          ContentType.liveStream,
          controller,
        ),
      _buildContentPage(
        controller.movieCategories,
        ContentType.vod,
        controller,
      ),
      _buildContentPage(
        controller.seriesCategories,
        ContentType.series,
        controller,
      ),
      XtreamCodePlaylistSettingsScreen(playlist: widget.playlist),
    ];
  }

  Widget _buildContentPage(
    List<CategoryViewModel> categories,
    ContentType contentType,
    XtreamCodeHomeController controller,
  ) {
    // Les boutons sont dans la barre du haut (PC et téléphone).
    return Scaffold(
      body: contentType == ContentType.liveStream
          ? _buildCategoryList(categories, contentType)
          : ContentBrowser(
              // Clé : la page se recharge si on masque/affiche des catégories.
              key: ValueKey(
                '${contentType.name}_${contentType == ContentType.vod ? controller.visibleMovieCategories.length : controller.visibleSeriesCategories.length}',
              ),
              categories: contentType == ContentType.vod
                  ? controller.visibleMovieCategories
                  : controller.visibleSeriesCategories,
              contentType: contentType,
            ),
    );
  }

  AppBar _buildAppBar(
    BuildContext context,
    XtreamCodeHomeController controller,
    ContentType contentType,
  ) {
    if (ResponsiveHelper.isDesktopOrTV(context)) {
      return _buildDesktopAppBar(context, contentType);
    }
    return _buildMobileAppBar(context, controller, contentType);
  }

  AppBar _buildDesktopAppBar(BuildContext context, ContentType contentType) {
    return AppBar(
      title: SelectableText(
        _getDesktopTitle(context, contentType),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      elevation: 0,
      actions: [
        if (contentType != ContentType.liveStream) const KidsModeButton(),
        if (contentType != ContentType.liveStream)
          IconButton(
            tooltip: 'Rechercher par acteur',
            icon: const Icon(Icons.person_search),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ActorSearchScreen()),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.search),
          onPressed: () => _navigateToSearch(context, contentType),
        ),
      ],
    );
  }

  String _getDesktopTitle(BuildContext context, ContentType contentType) {
    switch (contentType) {
      case ContentType.liveStream:
        return context.loc.live_streams;
      case ContentType.vod:
        return context.loc.movies;
      case ContentType.series:
        return context.loc.series_plural;
    }
  }

  AppBar _buildMobileAppBar(
    BuildContext context,
    XtreamCodeHomeController controller,
    ContentType contentType,
  ) {
    return AppBar(
      title: SelectableText(
        controller.getPageTitle(context),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      elevation: 0,
      actions: [
        if (contentType != ContentType.liveStream) const KidsModeButton(),
        if (contentType != ContentType.liveStream)
          IconButton(
            tooltip: 'Rechercher par acteur',
            icon: const Icon(Icons.person_search),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ActorSearchScreen()),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.search),
          onPressed: () => _navigateToSearch(context, contentType),
        ),
      ],
    );
  }

  void _navigateToSearch(BuildContext context, ContentType contentType) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchScreen(contentType: contentType),
      ),
    );
  }

  Widget _buildCategoryList(
    List<CategoryViewModel> categories,
    ContentType contentType,
  ) {
    return Scrollbar(
      controller: _scrollController,
      interactive: true,
      child: ListView.builder(
        controller: _scrollController,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: categories.length,
        itemBuilder: (context, index) =>
            _buildCategorySection(categories[index], contentType),
      ),
    );
  }

  Widget _buildCategorySection(
    CategoryViewModel category,
    ContentType contentType,
  ) {
    return CategorySection(
      category: category,
      cardWidth: ResponsiveHelper.getCardWidth(context),
      cardHeight: ResponsiveHelper.getCardHeight(context),
      onSeeAllTap: () => _navigateToCategoryDetail(category),
      onContentTap: (content) => navigateByContentType(context, content),
    );
  }

  void _navigateToCategoryDetail(CategoryViewModel category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CategoryDetailScreen(category: category),
      ),
    );
  }

  BottomNavigationBar _buildBottomNavigationBar(
    BuildContext context,
    XtreamCodeHomeController controller,
  ) {
    return BottomNavigationBar(
      currentIndex: controller.currentIndex,
      onTap: controller.onNavigationTap,
      type: BottomNavigationBarType.fixed,
      items: _buildBottomNavigationItems(context),
    );
  }

  List<BottomNavigationBarItem> _buildBottomNavigationItems(
    BuildContext context,
  ) {
    return _getNavigationItems(context).map((item) {
      return BottomNavigationBarItem(icon: Icon(item.icon), label: item.label);
    }).toList();
  }

  Widget _buildDesktopNavigationBar(
    BuildContext context,
    XtreamCodeHomeController controller,
    BoxConstraints constraints,
  ) {
    final navWidth = _getNavigationWidth(constraints.maxWidth);
    return Container(
      width: navWidth,
      decoration: _getNavigationBarDecoration(context),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildDesktopNavigationItems(context, controller, constraints),
        ],
      ),
    );
  }

  Widget _buildDesktopNavigationItems(
    BuildContext context,
    XtreamCodeHomeController controller,
    BoxConstraints constraints,
  ) {
    final items = _getNavigationItems(context);
    final sizes = _getNavigationSizes(constraints.maxWidth);
    return Column(
      children: items.map((item) {
        final isSelected = controller.currentIndex == item.index;
        return _buildNavigationItem(
          context,
          item,
          isSelected,
          sizes,
          () => controller.onNavigationTap(item.index),
        );
      }).toList(),
    );
  }

  Widget _buildNavigationItem(
    BuildContext context,
    NavigationItem item,
    bool isSelected,
    NavigationSizes sizes,
    VoidCallback onTap,
  ) {
    return Focus(
      onFocusChange: (hasFocus) {
        setState(() => _hoveredIndex = hasFocus ? item.index : null);
      },
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          height: sizes.itemHeight,
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).colorScheme.primaryContainer
                : (_hoveredIndex == item.index
                      ? Colors.grey.withOpacity(0.2)
                      : Colors.transparent),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                item.icon,
                color: _getIconColor(context, isSelected),
                size: sizes.iconSize,
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                style: TextStyle(
                  color: _getTextColor(context, isSelected),
                  fontSize: sizes.fontSize,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration _getNavigationBarDecoration(BuildContext context) {
    return BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        right: BorderSide(color: Theme.of(context).dividerColor, width: 0.5),
      ),
    );
  }

  double _getNavigationWidth(double screenWidth) {
    return screenWidth >= _largeScreenBreakpoint
        ? _largeNavWidth
        : _defaultNavWidth;
  }

  NavigationSizes _getNavigationSizes(double screenWidth) {
    final isLargeScreen = screenWidth >= _largeScreenBreakpoint;
    return NavigationSizes(
      itemHeight: isLargeScreen ? _largeItemHeight : _defaultItemHeight,
      iconSize: isLargeScreen ? _largeIconSize : _defaultIconSize,
      fontSize: isLargeScreen ? _largeFontSize : _defaultFontSize,
    );
  }

  Color _getIconColor(BuildContext context, bool isSelected) {
    return isSelected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurface;
  }

  Color _getTextColor(BuildContext context, bool isSelected) {
    return isSelected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurface;
  }

  List<NavigationItem> _getNavigationItems(BuildContext context) {
    return [
      NavigationItem(icon: Icons.history, label: context.loc.history, index: 0),
      NavigationItem(icon: Icons.live_tv, label: context.loc.live, index: 1),
      NavigationItem(
        icon: Icons.movie_outlined,
        label: context.loc.movie,
        index: 2,
      ),
      NavigationItem(
        icon: Icons.tv,
        label: context.loc.series_plural,
        index: 3,
      ),
      NavigationItem(
        icon: Icons.settings,
        label: context.loc.settings,
        index: 4,
      ),
    ];
  }
}

class NavigationItem {
  final IconData icon;
  final String label;
  final int index;

  const NavigationItem({
    required this.icon,
    required this.label,
    required this.index,
  });
}

class NavigationSizes {
  final double itemHeight;
  final double iconSize;
  final double fontSize;

  const NavigationSizes({
    required this.itemHeight,
    required this.iconSize,
    required this.fontSize,
  });
}

/// Fine barre sous la barre du haut : mise à jour du catalogue,
/// synchronisation des favoris.
class _BackgroundBar extends StatelessWidget {
  const _BackgroundBar();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<(String, double?)?>(
      valueListenable: BackgroundTasks.status,
      builder: (context, st, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: st == null
              ? const SizedBox(width: double.infinity)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LinearProgressIndicator(value: st.$2, minHeight: 2),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 3),
                      child: Text(st.$1, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
