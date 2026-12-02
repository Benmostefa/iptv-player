import 'package:flutter/foundation.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/favorite_lists.dart';
import 'package:flutter/material.dart';

/// Deux boutons : ♥ "Seul" et "En famille".
class FavoriteListButtons extends StatefulWidget {
  final ContentItem item;
  final bool compact;
  const FavoriteListButtons({super.key, required this.item, this.compact = false});

  @override
  State<FavoriteListButtons> createState() => _FavoriteListButtonsState();
}

class _FavoriteListButtonsState extends State<FavoriteListButtons> {
  Set<FavoriteList> _lists = {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final l = await FavoriteLists.currentLists(widget.item);
    if (mounted) setState(() => _lists = l);
  }

  Future<void> _toggle(FavoriteList list) async {
    final had = _lists.contains(list);
    final l = await FavoriteLists.toggle(widget.item, list);
    if (!mounted) return;
    setState(() => _lists = l);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(had
            ? 'Retiré de « ${FavoriteLists.label(list)} »'
            : 'Ajouté à « ${FavoriteLists.label(list)} »'),
      ));
  }

  Widget _button(FavoriteList list, IconData on, IconData off, String label) {
    final active = _lists.contains(list);
    final color = list == FavoriteList.family ? Colors.lightBlueAccent : Colors.redAccent;
    return FilledButton.tonalIcon(
      onPressed: () => _toggle(list),
      icon: Icon(active ? on : off, color: active ? color : Colors.white),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: active ? color.withOpacity(0.22) : Colors.white.withOpacity(0.12),
        foregroundColor: Colors.white,
        side: BorderSide(color: active ? color : Colors.white24),
        padding: widget.compact
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
            : const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        _button(FavoriteList.solo, Icons.favorite, Icons.favorite_border, 'Seul'),
        _button(FavoriteList.family, Icons.family_restroom, Icons.family_restroom, 'En famille'),
      ],
    );
  }
}

/// Petit ♥ qui apparaît au survol d'une affiche ; un clic propose
/// "Seul" ou "En famille".
class HoverFavoriteOverlay extends StatefulWidget {
  final ContentItem item;
  final Widget child;
  const HoverFavoriteOverlay({super.key, required this.item, required this.child});

  @override
  State<HoverFavoriteOverlay> createState() => _HoverFavoriteOverlayState();
}

class _HoverFavoriteOverlayState extends State<HoverFavoriteOverlay> {
  bool _hover = false;
  Set<FavoriteList>? _lists;

  /// Téléphone / tablette : pas de souris, le cœur est toujours visible.
  static bool get _touch =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (_touch) {
      _refresh();
      FavoriteLists.revision.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    if (_touch) FavoriteLists.revision.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final l = await FavoriteLists.currentLists(widget.item);
    if (mounted) setState(() => _lists = l);
  }

  Future<void> _onEnter() async {
    setState(() => _hover = true);
    final l = await FavoriteLists.currentLists(widget.item);
    if (mounted) setState(() => _lists = l);
  }

  Future<void> _openMenu(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final pos = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(Offset.zero, ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    final lists = _lists ?? {};
    final choice = await showMenu<FavoriteList>(
      context: context,
      position: pos,
      items: [
        for (final l in FavoriteList.values)
          CheckedPopupMenuItem<FavoriteList>(
            value: l,
            checked: lists.contains(l),
            child: Text(l == FavoriteList.family ? '👨‍👩‍👧 En famille' : '👤 Seul'),
          ),
      ],
    );
    if (choice == null) return;
    final updated = await FavoriteLists.toggle(widget.item, choice);
    if (mounted) setState(() => _lists = updated);
  }

  @override
  Widget build(BuildContext context) {
    final isFav = (_lists ?? {}).isNotEmpty;
    return MouseRegion(
      onEnter: (_) => _onEnter(),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (_hover || _touch)
            Positioned(
              right: 6,
              bottom: 34,
              child: Builder(
                builder: (bctx) => Material(
                  color: Colors.black87,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _openMenu(bctx),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        isFav ? Icons.favorite : Icons.favorite_border,
                        color: isFav ? Colors.redAccent : Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
