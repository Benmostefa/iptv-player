import 'package:another_iptv_player/screens/cover_flow_screen.dart';
import 'package:another_iptv_player/widgets/sync_dialog.dart';
import 'package:another_iptv_player/screens/remote_screen.dart';
import 'package:another_iptv_player/widgets/clock_weather.dart';
import 'package:another_iptv_player/screens/profiles_screen.dart';
import 'package:another_iptv_player/utils/app_brand.dart';
import 'package:another_iptv_player/widgets/connection_test_dialog.dart';
import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/widgets/kids_guard.dart';
import 'package:another_iptv_player/widgets/subscription_account_card.dart';
import 'package:flutter/material.dart';

/// Barre du haut façon Netflix : Films, Séries, TV, Favoris à gauche ;
/// recherche, réglages et profil à droite.
class TopNavBar extends StatelessWidget {
  final int currentIndex;
  final void Function(int index) onSelect;
  final VoidCallback onSearch;
  final Playlist playlist;
  final void Function(Playlist updated) onRenewed;
  final VoidCallback onRefresh;

  const TopNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onSearch,
    required this.playlist,
    required this.onRenewed,
    required this.onRefresh,
  });

  // Index des pages : 0 favoris/historique, 1 TV, 2 films, 3 séries, 4 réglages.
  static const _items = <(String, int)>[
    ('Films', 2),
    ('Séries', 3),
    ('TV', 1),
    ('Mes favoris', 0),
  ];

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
              const Spacer(),
              if (currentIndex == 2 || currentIndex == 3) const KidsModeButton(),
              IconButton(
                tooltip: 'Rechercher par acteur / réalisateur',
                icon: const Icon(Icons.person_search),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ActorSearchScreen()),
                ),
              ),
              IconButton(
                tooltip: 'Rechercher',
                icon: const Icon(Icons.search),
                onPressed: onSearch,
              ),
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
              IconButton(
                tooltip: 'Actualiser (recharger les films, séries et chaînes)',
                icon: const Icon(Icons.refresh),
                onPressed: onRefresh,
              ),
              IconButton(
                tooltip: 'Affiches en grand (Cover Flow)',
                icon: const Icon(Icons.view_carousel_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CoverFlowScreen()),
                ),
              ),
              IconButton(
                tooltip: 'Synchroniser les favoris avec le téléphone / la télé',
                icon: const Icon(Icons.sync),
                onPressed: () => showSyncDialog(context),
              ),
              const SizedBox(width: 8),
              const ClockWeather(),
              const ProfileSwitchButton(),
              ProfileButton(playlist: playlist, onRenewed: onRenewed),
              const SizedBox(width: 16),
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
              child: Row(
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
                  IconButton(
                    tooltip: 'Rechercher',
                    icon: const Icon(Icons.search),
                    onPressed: onSearch,
                  ),
                  // Téléphone : la télécommande directement dans la barre.
                  IconButton(
                    tooltip: 'Télécommande de la télé / du PC',
                    icon: const Icon(Icons.settings_remote),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const RemoteScreen()),
                    ),
                  ),
                  const ProfileSwitchButton(),
                  ProfileButton(playlist: playlist, onRenewed: onRenewed, compact: true),
                  PopupMenuButton<String>(
                    tooltip: 'Plus',
                    icon: const Icon(Icons.more_vert),
                    onSelected: (v) {
                      switch (v) {
                        case 'actor':
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ActorSearchScreen()),
                          );
                        case 'settings':
                          onSelect(4);
                        case 'test':
                          showConnectionTest(context);
                        case 'refresh':
                          onRefresh();
                        case 'sync':
                          showSyncDialog(context);
                        case 'remote':
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const RemoteScreen()),
                          );
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'remote',
                        child: ListTile(leading: Icon(Icons.settings_remote), title: Text('Télécommande de la télé')),
                      ),
                      PopupMenuItem(
                        value: 'actor',
                        child: ListTile(leading: Icon(Icons.person_search), title: Text('Recherche par acteur')),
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
                        value: 'refresh',
                        child: ListTile(leading: Icon(Icons.refresh), title: Text('Actualiser')),
                      ),
                      PopupMenuItem(
                        value: 'sync',
                        child: ListTile(leading: Icon(Icons.sync), title: Text('Synchroniser les favoris')),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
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
    final selected = currentIndex == index;
    return InkWell(
      onTap: () => onSelect(index),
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
    final name = _playlist.name;
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : '?';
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
      message: 'Mon abonnement (nouveau code, appareils connectés)',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: Text(
                  initial,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(width: widget.compact ? 6 : 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.compact) Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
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
              if (!widget.compact) const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }
}
