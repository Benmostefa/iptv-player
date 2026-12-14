import 'package:another_iptv_player/widgets/tv_tap.dart';
import 'package:another_iptv_player/utils/title_normalizer.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'dart:async';

import 'package:another_iptv_player/controllers/watch_history_controller.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/watch_history.dart';
import 'package:another_iptv_player/screens/discovery/discovery_widgets.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/services/watch_history_service.dart';
import 'package:another_iptv_player/utils/image_utils.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// « Continuer la lecture » : films / épisodes commencés, avec la barre
/// de progression. Un clic reprend la lecture là où tu t'es arrêté.
class ContinueWatchingRow extends StatefulWidget {
  final bool isTv;
  const ContinueWatchingRow({super.key, required this.isTv});

  @override
  State<ContinueWatchingRow> createState() => _ContinueWatchingRowState();
}

class _ContinueWatchingRowState extends State<ContinueWatchingRow> {
  final _service = WatchHistoryService();
  List<WatchHistory> _items = const [];
  bool _waitingReturn = false;
  Timer? _watch;

  @override
  void initState() {
    super.initState();
    _load();
    // Au retour du lecteur, la liste se met à jour (nouvelle position).
    _watch = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_waitingReturn) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        _waitingReturn = false;
        _load();
      }
    });
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  static double _progress(WatchHistory h) {
    final total = h.totalDuration?.inMilliseconds ?? 0;
    final done = h.watchDuration?.inMilliseconds ?? 0;
    return total <= 0 ? 0 : (done / total).clamp(0.0, 1.0);
  }

  Future<void> _load() async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return;
    try {
      // Films commencés sur un autre appareil (Trakt, une fois par lancement).
      await TraktSync.pullPlayback();
      final all = await _service.getContinueWatching(playlist.id);
      final type = widget.isTv ? ContentType.series : ContentType.vod;
      final seenSeries = <String>{};
      final list = <WatchHistory>[];
      for (final h in all) {
        if (h.contentType != type) continue;
        if ((h.totalDuration?.inSeconds ?? 0) < 120) continue;
        final p = _progress(h);
        if (p < 0.01 || p > 0.90) continue; // pas commencé, ou fini (générique)
        // Une seule carte par série : le dernier épisode regardé.
        if (h.seriesId != null && !seenSeries.add(h.seriesId!)) continue;
        list.add(h);
        if (list.length >= 20) break;
      }
      if (mounted) setState(() => _items = list);
    } catch (_) {}
  }

  /// Retire la carte : toutes les versions du film (4K, HD, autre langue),
  /// ou tous les épisodes commencés de la série — sinon une autre version
  /// ou l'épisode d'avant prenait aussitôt sa place.
  Future<void> _remove(WatchHistory h) async {
    final all = await _service.getContinueWatching(h.playlistId);
    final targets = all.where((x) {
      if (x.streamId == h.streamId) return true;
      if (x.contentType != h.contentType) return false;
      // Les épisodes / versions terminés restent dans l'historique (« vu »).
      final p = _progress(x);
      if (p > 0.90) return false;
      if (h.seriesId != null) return x.seriesId == h.seriesId;
      return ContentGrouping.isSameWork(h.title, x.title);
    }).toList();
    if (!targets.any((x) => x.streamId == h.streamId)) targets.add(h);
    for (final x in targets) {
      await _service.deleteWatchHistory(x.playlistId, x.streamId);
    }
    if (mounted) setState(() => _items = _items.where((x) => !targets.any((t) => t.streamId == x.streamId)).toList());
    _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${TitleNormalizer.parse(h.title).title} » retiré de « Continuer la lecture ».')),
      );
    }
  }

  /// « Déjà vu » : on le garde dans l'historique, mais comme terminé.
  Future<void> _markWatched(WatchHistory h) async {
    h.watchDuration = h.totalDuration;
    h.lastWatched = DateTime.now();
    await _service.saveWatchHistory(h);
    _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${h.title} » marqué comme vu.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final w = rowPosterWidth(context) * 1.75;
    return DiscoveryRow(
      title: 'Continuer la lecture',
      icon: Icons.play_circle_outline,
      // DiscoveryRow multiplie la hauteur par (largeur d'affiche / 145).
      height: (w * 9 / 16 + 40) * 145 / rowPosterWidth(context),
      children: [
        for (final h in _items)
          _ResumeCard(
            history: h,
            width: w,
            progress: _progress(h),
            onTap: () {
              _waitingReturn = true;
              WatchHistoryController().playContent(context, h);
            },
            onRemove: () => _remove(h),
            onWatched: () => _markWatched(h),
          ),
      ],
    );
  }
}

class _ResumeCard extends StatefulWidget {
  final WatchHistory history;
  final double width;
  final double progress;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final VoidCallback onWatched;
  const _ResumeCard({
    required this.history,
    required this.width,
    required this.progress,
    required this.onTap,
    required this.onRemove,
    required this.onWatched,
  });

  @override
  State<_ResumeCard> createState() => _ResumeCardState();
}

class _ResumeCardState extends State<_ResumeCard> {
  bool _hover = false;

  static bool get _touch =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _showOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                TitleNormalizer.parse(widget.history.title).title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Retirer de « Continuer la lecture »'),
              onTap: () {
                Navigator.pop(ctx);
                widget.onRemove();
              },
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Déjà vu (terminé)'),
              onTap: () {
                Navigator.pop(ctx);
                widget.onWatched();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _remaining() {
    final h = widget.history;
    final left = (h.totalDuration ?? Duration.zero) - (h.watchDuration ?? Duration.zero);
    final m = left.inMinutes;
    if (m >= 60) return 'Reste ${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
    return 'Reste $m min';
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.history;
    final image = h.imagePath ?? '';
    return SizedBox(
      width: widget.width,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: TvTap(
          onTap: widget.onTap,
          onFocusChange: (f) => setState(() => _hover = f),
          // Appui long (téléphone) ou clic droit (PC) : retirer / déjà vu.
          onLongPress: () => _showOptions(context),
          onSecondaryTap: () => _showOptions(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (image.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: image,
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, -0.4),
                          memCacheWidth: 600,
                          errorWidget: (_, __, ___) => const ColoredBox(color: Colors.black26),
                        )
                      else
                        const ColoredBox(color: Colors.black26),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xCC000000)],
                            stops: [0.5, 1.0],
                          ),
                        ),
                      ),
                      Center(
                        child: AnimatedOpacity(
                          opacity: _hover ? 1 : 0.75,
                          duration: const Duration(milliseconds: 150),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.55),
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.play_arrow, color: Colors.white, size: 30),
                          ),
                        ),
                      ),
                      // Menu : déjà vu / retirer (toujours visible au doigt).
                      // Toujours présent (seulement caché) : si le bouton
                      // disparaissait quand la souris va sur le menu, le
                      // choix « Retirer » n'était jamais pris en compte.
                      Positioned(
                        top: 2,
                        right: 2,
                        child: AnimatedOpacity(
                          opacity: (_hover || _touch) ? 1 : 0,
                          duration: const Duration(milliseconds: 150),
                          child: PopupMenuButton<String>(
                            tooltip: 'Options',
                            icon: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                              child: const Icon(Icons.more_vert, size: 18, color: Colors.white),
                            ),
                            onSelected: (v) => v == 'seen' ? widget.onWatched() : widget.onRemove(),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'seen',
                                child: ListTile(
                                  leading: Icon(Icons.check_circle_outline),
                                  title: Text('Déjà vu (terminé)'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'remove',
                                child: ListTile(
                                  leading: Icon(Icons.close),
                                  title: Text('Retirer de la liste'),
                                ),
                              ),
                            ],
                          ),
                          ),
                        ),
                      Positioned(
                        left: 8,
                        bottom: 10,
                        child: Text(
                          _remaining(),
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: widget.progress,
                          minHeight: 4,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation(Color(0xFFFF6D00)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      h.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${(widget.progress * 100).round()} %',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
