import 'package:another_iptv_player/screens/cover_flow_screen.dart';
import 'package:another_iptv_player/widgets/sync_dialog.dart';
import 'package:another_iptv_player/screens/remote_screen.dart';
import 'package:another_iptv_player/widgets/clock_weather.dart';
import 'package:another_iptv_player/screens/profiles_screen.dart';
import 'package:another_iptv_player/utils/app_brand.dart';
import 'package:another_iptv_player/widgets/connection_test_dialog.dart';
import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/widgets/kids_guard.dart';
import 'package:another_iptv_player/widgets/subscription_account_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:another_iptv_player/services/profile_service.dart';

/// Barre du haut façon Netflix : Films, Séries, TV, Favoris, recherche et
/// Cover Flow à gauche ; réglages, test de connexion, météo et profil à droite.
/// La recherche s'ouvre dans la barre elle-même (les résultats s'affichent
/// dans la page).
class TopNavBar extends StatelessWidget {
  final int currentIndex;
  final void Function(int index) onSelect;
  final VoidCallback onSearch;
  final Playlist playlist;
  final void Function(Playlist updated) onRenewed;
  final VoidCallback onRefresh;

  /// Texte recherché ; null = recherche fermée.
  final String? searchQuery;
  final void Function(String? query)? onSearchChanged;

  const TopNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onSearch,
    required this.playlist,
    required this.onRenewed,
    required this.onRefresh,
    this.searchQuery,
    this.onSearchChanged,
  });

  // Index des pages : 0 favoris/historique, 1 TV, 2 films, 3 séries, 4 réglages.
  static const _items = <(String, int)>[
    ('Films', 2),
    ('Séries', 3),
    ('TV', 1),
    ('Mes favoris', 0),
  ];

  bool get _searching => searchQuery != null;

  void _openSearch() {
    if (onSearchChanged != null) {
      onSearchChanged!('');
    } else {
      onSearch();
    }
  }

  Widget _searchButton() => IconButton(
        tooltip: 'Rechercher un film, une série, un acteur, un réalisateur',
        icon: const Icon(Icons.search),
        onPressed: _openSearch,
      );

  Widget _coverFlowButton(BuildContext context) => IconButton(
        tooltip: 'Affiches en grand (Cover Flow)',
        icon: const Icon(Icons.view_carousel_outlined),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CoverFlowScreen()),
        ),
      );

  Widget _searchField() => _InlineSearchField(
        initial: searchQuery ?? '',
        onChanged: (q) => onSearchChanged?.call(q),
        onClose: () => onSearchChanged?.call(null),
      );

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).size.width < 900) return _compact(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      elevation: 2,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              const SizedBox(width: 24),
              Text(
                AppBrand.shortName,
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w900,
                  fontSize: 24,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(width: 32),
              for (final it in _items) _navItem(context, it.$1, it.$2),
              const SizedBox(width: 8),
              if (_searching) ...[
                // La recherche prend toute la place vers la droite.
                Expanded(child: _searchField()),
                const SizedBox(width: 16),
              ] else ...[
                _searchButton(),
                _coverFlowButton(context),
                const Spacer(),
                if (currentIndex == 2 || currentIndex == 3) const KidsModeButton(),
                IconButton(
                  tooltip: 'Réglages',
                  icon: Icon(
                    Icons.settings,
                    color: currentIndex == 4 ? scheme.primary : null,
                  ),
                  onPressed: () => onSelect(4),
                ),
                IconButton(
                  tooltip: 'Test de connexion (internet, serveur, vitesse)',
                  icon: const Icon(Icons.network_check),
                  onPressed: () => showConnectionTest(context),
                ),
                const SizedBox(width: 8),
                const ClockWeather(),
                const SizedBox(width: 4),
                ProfileButton(playlist: playlist, onRenewed: onRenewed),
                const SizedBox(width: 16),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Version téléphone : logo + icônes sur une ligne, onglets en dessous.
  Widget _compact(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      elevation: 2,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 52,
              child: _searching
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: _searchField(),
                    )
                  : Row(
                      children: [
                        const SizedBox(width: 14),
                        Text(
                          AppBrand.shortName,
                          style: TextStyle(
                            color: scheme.primary,
                            fontWeight: FontWeight.w900,
                            fontSize: 22,
                            letterSpacing: 2,
                          ),
                        ),
                        const Spacer(),
                        if (currentIndex == 2 || currentIndex == 3) const KidsModeButton(),
                        _searchButton(),
                        // Téléphone : la télécommande directement dans la barre.
                        IconButton(
                          tooltip: 'Télécommande de la télé / du PC',
                          icon: const Icon(Icons.settings_remote),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const RemoteScreen()),
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Plus',
                          icon: const Icon(Icons.more_vert),
                          onSelected: (v) {
                            switch (v) {
                              case 'cover':
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const CoverFlowScreen()),
                                );
                              case 'settings':
                                onSelect(4);
                              case 'test':
                                showConnectionTest(context);
                              case 'sync':
                                showSyncDialog(context);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'cover',
                              child: ListTile(leading: Icon(Icons.view_carousel_outlined), title: Text('Cover Flow')),
                            ),
                            PopupMenuItem(
                              value: 'settings',
                              child: ListTile(leading: Icon(Icons.settings), title: Text('Réglages')),
                            ),
                            PopupMenuItem(
                              value: 'test',
                              child: ListTile(leading: Icon(Icons.network_check), title: Text('Test de connexion')),
                            ),
                            PopupMenuItem(
                              value: 'sync',
                              child: ListTile(leading: Icon(Icons.sync), title: Text('Synchroniser les favoris')),
                            ),
                          ],
                        ),
                        ProfileButton(playlist: playlist, onRenewed: onRenewed, compact: true),
                        const SizedBox(width: 8),
                      ],
                    ),
            ),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                children: [for (final it in _items) _navItem(context, it.$1, it.$2)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(BuildContext context, String label, int index) {
    final scheme = Theme.of(context).colorScheme;
    final selected = currentIndex == index && !_searching;
    return InkWell(
      onTap: () {
        if (_searching) onSearchChanged?.call(null);
        onSelect(index);
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? scheme.onSurface : scheme.onSurface.withOpacity(0.65),
              ),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 3,
              width: selected ? 28 : 0,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Champ de recherche qui s'ouvre dans la barre du haut.
class _InlineSearchField extends StatefulWidget {
  final String initial;
  final void Function(String) onChanged;
  final VoidCallback onClose;
  const _InlineSearchField({required this.initial, required this.onChanged, required this.onClose});

  @override
  State<_InlineSearchField> createState() => _InlineSearchFieldState();
}

class _InlineSearchFieldState extends State<_InlineSearchField> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  double _width = 0;

  @override
  void initState() {
    super.initState();
    // Petit effet : le champ s'agrandit vers la droite.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _width = 1);
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => Align(
        alignment: Alignment.centerLeft,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          width: _width == 0 ? 48 : box.maxWidth,
          height: 42,
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onClose},
            child: TextField(
              controller: _c,
              focusNode: _focus,
              onChanged: widget.onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Titre d\'un film ou d\'une série, acteur ou réalisateur…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Fermer la recherche',
                  icon: const Icon(Icons.close),
                  onPressed: widget.onClose,
                ),
                filled: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Icône de profil : nom + jours restants ; un clic ouvre "Mon abonnement"
/// (état, appareils connectés, nouveau code).
class ProfileButton extends StatefulWidget {
  final Playlist playlist;
  final void Function(Playlist updated) onRenewed;

  /// Téléphone : seulement l'avatar et les jours restants.
  final bool compact;
  const ProfileButton({super.key, required this.playlist, required this.onRenewed, this.compact = false});

  @override
  State<ProfileButton> createState() => _ProfileButtonState();
}

class _ProfileButtonState extends State<ProfileButton> {
  int? _daysLeft;
  bool _expired = false;
  bool _offline = false;

  Playlist get _playlist =>
      AppState.currentPlaylist?.id == widget.playlist.id ? AppState.currentPlaylist! : widget.playlist;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = _playlist;
    final s = await checkXtreamAccount(p.url ?? '', p.username ?? '', p.password ?? '');
    if (!mounted) return;
    setState(() {
      _offline = s.offline;
      _expired = !s.ok && !s.offline;
      _daysLeft = s.expires?.difference(DateTime.now()).inDays;
    });
  }

  /// Menu du profil : changer de profil ou voir l'abonnement.
  Future<void> _menu() async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return _open();
    final pos = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(box.size.bottomLeft(Offset.zero), ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    final v = await showMenu<String>(
      context: context,
      position: pos,
      items: [
        PopupMenuItem(
          value: 'profile',
          child: ListTile(
            leading: const Icon(Icons.switch_account),
            title: Text('Changer de profil (${ProfileService.active.value.name})'),
          ),
        ),
        PopupMenuItem(
          value: 'sub',
          child: ListTile(
            leading: const Icon(Icons.card_membership),
            title: Text('Mon abonnement · ${_playlist.name}'),
          ),
        ),
      ],
    );
    if (!mounted) return;
    if (v == 'profile') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WhoIsWatchingScreen()));
    } else if (v == 'sub') {
      _open();
    }
  }

  Future<void> _open() async {
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: SubscriptionAccountCard(
              playlist: _playlist,
              onRenewed: (updated) {
                Navigator.of(ctx).pop();
                widget.onRenewed(updated);
              },
            ),
          ),
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final Color badgeColor;
    final String badge;
    if (_offline) {
      badgeColor = Colors.grey;
      badge = 'Hors ligne';
    } else if (_expired) {
      badgeColor = Colors.red;
      badge = 'Expiré';
    } else if (_daysLeft == null) {
      badgeColor = Colors.grey;
      badge = '…';
    } else {
      badgeColor = _daysLeft! <= 3
          ? Colors.red
          : _daysLeft! <= 7
              ? Colors.orange
              : Colors.green;
      badge = widget.compact ? '${_daysLeft!} j' : '${_daysLeft!} j restants';
    }
    return Tooltip(
      message: 'Profil et abonnement',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: _menu,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Avatar du profil, en rond (plus d'initiale du fournisseur).
              ValueListenableBuilder<Profile>(
                valueListenable: ProfileService.active,
                builder: (_, p, __) => ProfileAvatarView(avatar: p.avatar, size: widget.compact ? 32 : 38, round: true),
              ),
              SizedBox(width: widget.compact ? 4 : 8),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              if (!widget.compact) const Icon(Icons.arrow_drop_down, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
