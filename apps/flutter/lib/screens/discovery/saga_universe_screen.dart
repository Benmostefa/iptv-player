import 'package:another_iptv_player/widgets/tv_tap.dart';
import 'package:another_iptv_player/data/discovery_catalog.dart';
import 'package:another_iptv_player/data/saga_lore.dart';
import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/image_utils.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Page « Univers » d'une saga : personnages, objets (Pierres d'Infinité,
/// Horcruxes, sabres laser...), grandes étapes. Se parcourt de haut en bas.
class SagaUniverseScreen extends StatefulWidget {
  final SagaDef saga;
  final SagaLore lore;
  const SagaUniverseScreen({super.key, required this.saga, required this.lore});

  @override
  State<SagaUniverseScreen> createState() => _SagaUniverseScreenState();
}

class _SagaUniverseScreenState extends State<SagaUniverseScreen> {
  late final List<GlobalKey> _keys = [for (final _ in widget.lore.sections) GlobalKey()];

  void _jump(int i) {
    final ctx = _keys[i].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lore = widget.lore;
    final size = MediaQuery.of(context).size;
    return Theme(
      data: ThemeData(brightness: Brightness.dark, useMaterial3: true, colorSchemeSeed: lore.accent),
      child: Scaffold(
        backgroundColor: const Color(0xFF07070B),
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: (size.height * 0.55).clamp(320.0, 560.0),
              backgroundColor: const Color(0xFF07070B),
              title: Text('Univers ${widget.saga.name}'),
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                background: _Hero(saga: widget.saga, lore: lore),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _NavBar(
                sections: lore.sections,
                accent: lore.accent,
                onTap: _jump,
              ),
            ),
            for (var i = 0; i < lore.sections.length; i++) ...[
              SliverToBoxAdapter(
                child: _SectionTitle(key: _keys[i], section: lore.sections[i], accent: lore.accent),
              ),
              if (lore.sections[i].characters.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 600,
                      mainAxisExtent: 240,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, j) => _CharacterCard(c: lore.sections[i].characters[j]),
                      childCount: lore.sections[i].characters.length,
                    ),
                  ),
                ),
              if (lore.sections[i].items.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 380,
                      mainAxisExtent: 290,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, j) => _ItemCard(item: lore.sections[i].items[j]),
                      childCount: lore.sections[i].items.length,
                    ),
                  ),
                ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 60)),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final SagaDef saga;
  final SagaLore lore;
  const _Hero({required this.saga, required this.lore});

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
                colors: [Color(0x55000000), Color(0x88000000), Color(0xFF07070B)],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xCC000000), Color(0x00000000)],
                stops: [0.0, 0.7],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(36, 90, 36, 36),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (art.data?.logo != null)
                      SizedBox(
                        height: 110,
                        child: CachedNetworkImage(
                          imageUrl: art.data!.logo!,
                          fit: BoxFit.contain,
                          alignment: Alignment.centerLeft,
                        ),
                      )
                    else
                      Text(saga.name,
                          style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w900, color: Colors.white)),
                    const SizedBox(height: 14),
                    Text(
                      lore.tagline.toUpperCase(),
                      style: TextStyle(
                        color: lore.accent,
                        letterSpacing: 3,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      lore.intro,
                      style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavBar extends SliverPersistentHeaderDelegate {
  final List<LoreSection> sections;
  final Color accent;
  final void Function(int) onTap;
  _NavBar({required this.sections, required this.accent, required this.onTap});

  @override
  double get minExtent => 56;
  @override
  double get maxExtent => 56;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: const Color(0xF007070B),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: sections.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => Center(
          child: ActionChip(
            avatar: Icon(sections[i].icon, size: 18, color: accent),
            label: Text(sections[i].title),
            onPressed: () => onTap(i),
            shape: StadiumBorder(side: BorderSide(color: accent.withValues(alpha: 0.5))),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _NavBar old) => old.sections != sections;
}

class _SectionTitle extends StatelessWidget {
  final LoreSection section;
  final Color accent;
  const _SectionTitle({super.key, required this.section, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 44, 28, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(section.icon, color: accent, size: 30),
              const SizedBox(width: 12),
              Text(
                section.title,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: 90,
            height: 4,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: LinearGradient(colors: [accent, accent.withValues(alpha: 0)]),
            ),
          ),
          if (section.intro != null) ...[
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Text(section.intro!,
                  style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.5)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Carte qui grossit légèrement au survol de la souris.
class _Hover extends StatefulWidget {
  final Widget child;
  final Color glow;
  final VoidCallback? onTap;
  const _Hover({required this.child, required this.glow, this.onTap});

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _on = true),
      onExit: (_) => setState(() => _on = false),
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: TvTap(
        onTap: widget.onTap,
        onFocusChange: (f) => setState(() => _on = f),
        child: AnimatedScale(
          scale: _on ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 180),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: widget.glow.withValues(alpha: _on ? 0.9 : 0.25), width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: widget.glow.withValues(alpha: _on ? 0.45 : 0.12),
                  blurRadius: _on ? 30 : 14,
                ),
              ],
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [widget.glow.withValues(alpha: 0.22), const Color(0xFF111118)],
                stops: const [0.0, 0.6],
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

final Map<String, Future<TmdbPerson?>> _people = {};

class _CharacterCard extends StatelessWidget {
  final LoreCharacter c;
  const _CharacterCard({required this.c});

  @override
  Widget build(BuildContext context) {
    final future = c.actor == null
        ? Future<TmdbPerson?>.value(null)
        : (_people[c.actor!] ??= TmdbService.instance.findPerson(c.actor!));
    return FutureBuilder<TmdbPerson?>(
      future: future,
      builder: (context, snap) {
        final p = snap.data;
        return _Hover(
          glow: c.color,
          onTap: p == null
              ? null
              : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ActorFilmographyScreen(personId: p.id, name: p.name, photoUrl: p.photoUrl),
                    ),
                  ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 160,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (p?.photoUrl != null)
                      CachedNetworkImage(
                        imageUrl: p!.photoUrl!.replaceFirst('/w185/', '/h632/'),
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                      )
                    else
                      ColoredBox(
                        color: c.color.withValues(alpha: 0.4),
                        child: const Icon(Icons.person, size: 60, color: Colors.white54),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Colors.transparent, const Color(0xFF111118).withValues(alpha: 0.9)],
                          stops: const [0.6, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.name.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                          color: Colors.white,
                        ),
                      ),
                      if (c.alias != null)
                        Text(c.alias!,
                            style: TextStyle(
                              color: Color.lerp(c.color, Colors.white, 0.45),
                              fontWeight: FontWeight.w700,
                            )),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Text(
                          c.bio,
                          overflow: TextOverflow.fade,
                          style: const TextStyle(color: Colors.white70, height: 1.45, fontSize: 13.5),
                        ),
                      ),
                      if (c.actor != null)
                        Row(
                          children: [
                            const Icon(Icons.movie_creation_outlined, size: 14, color: Colors.white38),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Joué par ${c.actor}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                    ],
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

class _ItemCard extends StatelessWidget {
  final LoreItem item;
  const _ItemCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return _Hover(
      glow: item.color,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 92, child: Center(child: LoreVisualWidget(item: item))),
            const SizedBox(height: 12),
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
            ),
            if (item.subtitle != null)
              Text(item.subtitle!,
                  style: TextStyle(color: Color.lerp(item.color, Colors.white, 0.3), fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Expanded(
              child: Text(
                item.description,
                overflow: TextOverflow.fade,
                style: const TextStyle(color: Colors.white70, height: 1.4, fontSize: 13.5),
              ),
            ),
            if (item.where != null)
              Row(
                children: [
                  Icon(Icons.place_outlined, size: 14, color: item.color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.where!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

String _initial(String name) {
  final m = RegExp(r"^(Phase|Phases)\s+(\d)").firstMatch(name);
  if (m != null) return m.group(2)!;
  final cleaned = name.replaceFirst(RegExp(r"^(Les |Le |La |L'|L’)", caseSensitive: false), '');
  return cleaned.isEmpty ? '?' : cleaned.characters.first.toUpperCase();
}

/// Dessin lumineux d'un objet : gemme, sabre, anneau ou blason.
class LoreVisualWidget extends StatelessWidget {
  final LoreItem item;
  const LoreVisualWidget({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final c = item.color;
    final light = Color.lerp(c, Colors.white, 0.55)!;
    final dark = Color.lerp(c, Colors.black, 0.45)!;
    final glow = [BoxShadow(color: c.withValues(alpha: 0.75), blurRadius: 34, spreadRadius: 2)];
    switch (item.visual) {
      case LoreVisual.gem:
        return Transform.rotate(
          angle: 0.785398,
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [light, c, dark],
              ),
              boxShadow: glow,
            ),
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
        );
      case LoreVisual.saber:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 14,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFE0E0E0), Color(0xFF616161), Color(0xFF9E9E9E)],
                ),
              ),
            ),
            Container(
              width: 170,
              height: 9,
              decoration: BoxDecoration(
                color: Color.lerp(c, Colors.white, 0.75),
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
                boxShadow: [
                  BoxShadow(color: c, blurRadius: 14, spreadRadius: 3),
                  BoxShadow(color: c.withValues(alpha: 0.6), blurRadius: 30, spreadRadius: 4),
                ],
              ),
            ),
          ],
        );
      case LoreVisual.ring:
        return Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c, width: 9),
            boxShadow: glow,
          ),
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: light.withValues(alpha: 0.7), width: 1.5),
            ),
          ),
        );
      case LoreVisual.emblem:
        return Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [light, c, dark], stops: const [0.0, 0.55, 1.0]),
            boxShadow: glow,
            border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
          ),
          alignment: Alignment.center,
          child: Text(
            _initial(item.name),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
            ),
          ),
        );
    }
  }
}
