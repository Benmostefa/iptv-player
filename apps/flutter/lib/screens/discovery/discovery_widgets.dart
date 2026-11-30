import 'package:another_iptv_player/screens/discovery/tmdb_info_screen.dart';
import 'package:another_iptv_player/utils/image_utils.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:another_iptv_player/widgets/content_card.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Ligne horizontale avec titre, qui défile à la molette.
class DiscoveryRow extends StatefulWidget {
  final String title;
  final IconData? icon;
  final double height;
  final List<Widget> children;
  final VoidCallback? onSeeAll;

  const DiscoveryRow({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.height = 230,
    this.onSeeAll,
  });

  @override
  State<DiscoveryRow> createState() => _DiscoveryRowState();
}

class _DiscoveryRowState extends State<DiscoveryRow> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_controller.hasClients) return;
    final p = _controller.position;
    _controller.animateTo(
      (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.children.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    widget.title,
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (widget.onSeeAll != null)
                  TextButton(onPressed: widget.onSeeAll, child: const Text('Tout voir')),
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _scrollBy(-600),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _scrollBy(600),
                ),
              ],
            ),
          ),
          SizedBox(
            // Lignes plus hautes sur les grands écrans (affiches plus grandes).
            height: widget.height * (rowPosterWidth(context) / 145),
            child: Listener(
              onPointerSignal: (e) {
                if (e is PointerScrollEvent && _controller.hasClients) {
                  final p = _controller.position;
                  final d = e.scrollDelta.dy != 0 ? e.scrollDelta.dy : e.scrollDelta.dx;
                  _controller.jumpTo((p.pixels + d).clamp(p.minScrollExtent, p.maxScrollExtent));
                }
              },
              child: ListView.separated(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: widget.children.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => widget.children[i],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Affiche d'un contenu de l'abonnement (taille fixe pour les lignes).
class PosterTile extends StatelessWidget {
  final ContentItem item;
  final double width;
  const PosterTile({super.key, required this.item, this.width = 145});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: ContentCard(
        content: item,
        width: width,
        onTap: () => navigateByContentType(context, item),
      ),
    );
  }
}

/// Affiche numérotée du Top 10 (gros chiffre à gauche).
class NumberedPosterTile extends StatelessWidget {
  final int rank;
  final ContentItem item;
  const NumberedPosterTile({super.key, required this.rank, required this.item});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 215,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            bottom: -18,
            child: Text(
              '$rank',
              style: TextStyle(
                fontSize: 150,
                height: 1,
                fontWeight: FontWeight.w900,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4
                  ..color = Colors.grey.shade500,
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 140,
            child: ContentCard(
              content: item,
              width: 140,
              onTap: () => navigateByContentType(context, item),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte d'information pour un titre (pas forcément dans l'abonnement) :
/// affiche TMDB, date, et un bandeau "Disponible" ou "Pas dans l'abonnement".
class InfoPosterTile extends StatelessWidget {
  final DiscoveryEntry entry;
  final double width;
  final bool showDate;
  const InfoPosterTile({super.key, required this.entry, this.width = 145, this.showDate = true});

  String? _date() {
    if (entry.label != null) return entry.label;
    final d = entry.tmdb.date;
    if (d == null || d.length < 10) return entry.tmdb.year;
    return '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final available = entry.available;
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        // Disponible : on ouvre la fiche ; sinon la fiche d'information.
        onTap: available
            ? () => navigateByContentType(context, entry.item!)
            : () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => TmdbInfoScreen(item: entry.tmdb)),
                ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (entry.tmdb.posterUrl != null)
                      Opacity(
                        opacity: available ? 1 : 0.55,
                        child: CachedNetworkImage(imageUrl: entry.tmdb.posterUrl!, fit: BoxFit.cover, memCacheWidth: 400),
                      )
                    else
                      Container(
                        color: Colors.grey.shade900,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(8),
                        child: Text(entry.tmdb.title, textAlign: TextAlign.center),
                      ),
                    if (entry.wins != null && entry.wins! > 0)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Tooltip(
                          message: '${entry.wins} ${entry.tmdb.isTv ? 'Emmy Awards' : 'Oscars'} gagnés',
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFB8860B),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black54)],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.emoji_events, size: 14, color: Colors.white),
                                const SizedBox(width: 3),
                                Text(
                                  '${entry.wins}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                        color: available ? Colors.green.shade700 : Colors.black87,
                        child: Text(
                          available ? '▶ Dans ton abonnement' : 'Pas encore disponible',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              entry.tmdb.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (showDate && _date() != null)
              Text(_date()!, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

/// Grosse tuile (saga, studio, récompense) : logo ou nom sur fond coloré.
class LogoTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? logoUrl;
  final Color color;
  final VoidCallback onTap;
  final double width;
  final IconData? icon;

  const LogoTile({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.logoUrl,
    this.color = const Color(0xFF1E3A5F),
    this.width = 210,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, Color.lerp(color, Colors.black, 0.55)!],
              ),
              border: Border.all(color: Colors.white24),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (logoUrl != null)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.92),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: CachedNetworkImage(imageUrl: logoUrl!, fit: BoxFit.contain),
                      ),
                    )
                  else ...[
                    if (icon != null) Icon(icon, color: Colors.white70, size: 30),
                    Text(
                      title.toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                  if (subtitle != null || logoUrl != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      logoUrl != null ? title : subtitle!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grille réutilisable pour une liste de résultats (saga, studio...).
class DiscoveryGridScreen extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Future<List<DiscoveryEntry>> future;

  /// Montrer aussi ce qui n'est pas dans l'abonnement (grisé).
  final bool showMissing;

  const DiscoveryGridScreen({
    super.key,
    required this.title,
    required this.future,
    this.subtitle,
    this.showMissing = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            if (subtitle != null)
              Text(subtitle!, style: const TextStyle(fontSize: 13, color: Colors.grey)),
          ],
        ),
      ),
      body: DiscoveryGrid(future: future, showMissing: showMissing),
    );
  }
}

/// Tri d'une grille de résultats.
enum DiscoverySort { original, yearDesc, yearAsc, wins }

class DiscoveryGrid extends StatelessWidget {
  final Future<List<DiscoveryEntry>> future;
  final bool showMissing;
  final DiscoverySort sort;

  /// Éléments affichés au-dessus de la grille, qui défilent avec elle.
  final List<Widget> headerSlivers;
  const DiscoveryGrid({
    super.key,
    required this.future,
    this.showMissing = true,
    this.sort = DiscoverySort.original,
    this.headerSlivers = const [],
  });

  List<DiscoveryEntry> _sorted(List<DiscoveryEntry> list) {
    final l = [...list];
    int year(DiscoveryEntry e) => e.sortYear ?? int.tryParse(e.tmdb.year ?? '') ?? 0;
    switch (sort) {
      case DiscoverySort.original:
        return l;
      case DiscoverySort.yearDesc:
        l.sort((a, b) => year(b).compareTo(year(a)));
      case DiscoverySort.yearAsc:
        l.sort((a, b) => year(a).compareTo(year(b)));
      case DiscoverySort.wins:
        l.sort((a, b) => (b.wins ?? 0).compareTo(a.wins ?? 0));
    }
    return l;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<DiscoveryEntry>>(
      future: future,
      builder: (context, snap) {
        Widget withHeader(Widget body) => headerSlivers.isEmpty
            ? body
            : CustomScrollView(slivers: [
                ...headerSlivers,
                SliverFillRemaining(hasScrollBody: false, child: body),
              ]);
        if (snap.connectionState != ConnectionState.done) {
          return withHeader(const Center(
            child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()),
          ));
        }
        final all = _sorted(snap.data ?? []);
        final entries = showMissing ? all : all.where((e) => e.available).toList();
        if (entries.isEmpty) {
          return withHeader(const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Rien de trouvé dans ton abonnement pour l\'instant.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          ));
        }
        final availableCount = entries.where((e) => e.available).length;
        final width = MediaQuery.of(context).size.width;
        final cross = (width / 200).floor().clamp(2, 14);
        return CustomScrollView(
          slivers: [
            ...headerSlivers,
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  '$availableCount disponible${availableCount > 1 ? 's' : ''} dans ton abonnement'
                  '${showMissing && entries.length > availableCount ? ' · ${entries.length - availableCount} pas encore' : ''}',
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cross,
                  childAspectRatio: 0.55,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => InfoPosterTile(entry: entries[i], width: double.infinity),
                  childCount: entries.length,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Tuile avec image du film en fond, dégradé et logo du titre (sagas,
/// récompenses). Sans image, retombe sur un fond coloré avec le nom.
class ArtTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? backdropUrl;
  final String? logoUrl;
  final Color color;
  final VoidCallback onTap;
  final IconData? badgeIcon;
  final Color? titleColor;

  const ArtTile({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.backdropUrl,
    this.logoUrl,
    this.color = const Color(0xFF1E3A5F),
    this.badgeIcon,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Material(
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        color: color,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (backdropUrl != null)
                CachedNetworkImage(
                  imageUrl: backdropUrl!.replaceFirst('/w1280/', '/w780/'),
                  fit: BoxFit.cover,
                  memCacheWidth: 800,
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [color, Color.lerp(color, Colors.black, 0.6)!],
                    ),
                  ),
                ),
              // Dégradé pour faire ressortir le logo / le texte.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xE6000000), Color(0x33000000)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (logoUrl != null)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                          child: CachedNetworkImage(
                            imageUrl: logoUrl!,
                            fit: BoxFit.contain,
                            errorWidget: (_, __, ___) => _titleText(),
                          ),
                        ),
                      )
                    else
                      Expanded(child: Center(child: _titleText())),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (badgeIcon != null)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Icon(badgeIcon, color: titleColor ?? Colors.white, size: 22),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _titleText() => Text(
        title.toUpperCase(),
        textAlign: TextAlign.center,
        maxLines: 2,
        style: TextStyle(
          color: titleColor ?? Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 20,
          letterSpacing: 1.5,
          shadows: const [Shadow(blurRadius: 8, color: Colors.black)],
        ),
      );
}

/// Tuile de marque : logo (blanc ou d'origine) sur la couleur de la marque,
/// qui remplit tout le rectangle.
class BrandTile extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final Color color;
  final Color? tint;
  final VoidCallback onTap;

  const BrandTile({
    super.key,
    required this.name,
    required this.onTap,
    this.logoUrl,
    this.color = const Color(0xFF1A1A1A),
    this.tint = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    final text = Center(
      child: Text(
        name,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: tint ?? Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 20,
        ),
      ),
    );
    Widget logo = logoUrl == null
        ? text
        : CachedNetworkImage(
            imageUrl: logoUrl!,
            fit: BoxFit.contain,
            errorWidget: (_, __, ___) => text,
          );
    if (logoUrl != null && tint != null) {
      logo = ColorFiltered(
        colorFilter: ColorFilter.mode(tint!, BlendMode.srcIn),
        child: logo,
      );
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Material(
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(color, Colors.white, 0.08)!, color, Color.lerp(color, Colors.black, 0.35)!],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
              child: logo,
            ),
          ),
        ),
      ),
    );
  }
}
