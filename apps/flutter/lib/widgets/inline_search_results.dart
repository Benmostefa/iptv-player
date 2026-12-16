import 'dart:async';

import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/content_grouping.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:another_iptv_player/widgets/content_card.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Résultats de la recherche de la barre du haut, affichés dans la page :
/// films, séries, puis acteurs / réalisateurs. Chaque partie apparaît dès
/// qu'elle est prête.
class InlineSearchResults extends StatefulWidget {
  final String query;
  const InlineSearchResults({super.key, required this.query});

  @override
  State<InlineSearchResults> createState() => _InlineSearchResultsState();
}

class _InlineSearchResultsState extends State<InlineSearchResults> {
  Timer? _debounce;
  int _run = 0;
  List<ContentItem>? _movies;
  List<ContentItem>? _series;
  List<TmdbPerson>? _people;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(InlineSearchResults old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _schedule();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    final q = widget.query.trim();
    final run = ++_run;
    setState(() {
      _movies = _series = null;
      _people = null;
    });
    if (q.length < 2) return;
    final repo = AppState.xtreamCodeRepository;
    if (repo != null) {
      repo.searchMovies(q).then((list) {
        if (!mounted || run != _run) return;
        setState(() => _movies = ContentGrouping.groupMovies([
              for (final x in list)
                ContentItem(x.streamId, x.name, x.streamIcon, ContentType.vod,
                    containerExtension: x.containerExtension, vodStream: x),
            ]));
      }).catchError((_) {
        if (mounted && run == _run) setState(() => _movies = const []);
      });
      repo.searchSeries(q).then((list) {
        if (!mounted || run != _run) return;
        setState(() => _series = [
              for (final x in list) ContentItem(x.seriesId, x.name, x.cover ?? '', ContentType.series, seriesStream: x),
            ]);
      }).catchError((_) {
        if (mounted && run == _run) setState(() => _series = const []);
      });
    }
    try {
      if (await TmdbService.instance.isConfigured) {
        final people = await TmdbService.instance.searchPeople(q);
        if (!mounted || run != _run) return;
        setState(() => _people = people.where((p) => p.photoUrl != null).take(20).toList());
      } else if (mounted && run == _run) {
        setState(() => _people = const []);
      }
    } catch (_) {
      if (mounted && run == _run) setState(() => _people = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query.trim();
    if (q.length < 2) {
      return const Center(
        child: Text(
          'Tape le titre d\'un film ou d\'une série, le nom d\'un acteur ou d\'un réalisateur.',
          style: TextStyle(color: Colors.grey, fontSize: 16),
          textAlign: TextAlign.center,
        ),
      );
    }
    final nothing = _movies != null &&
        _series != null &&
        _people != null &&
        _movies!.isEmpty &&
        _series!.isEmpty &&
        _people!.isEmpty;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        if (nothing)
          Padding(
            padding: const EdgeInsets.all(40),
            child: Center(
              child: Text('Aucun résultat pour « $q ».', style: const TextStyle(color: Colors.grey, fontSize: 16)),
            ),
          ),
        _section('Films', _movies),
        _section('Séries', _series),
        _peopleSection(),
      ],
    );
  }

  Widget _title(String t, {bool loading = false, int? count}) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 10),
        child: Row(
          children: [
            Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (count != null) ...[
              const SizedBox(width: 8),
              Text('$count', style: const TextStyle(color: Colors.grey)),
            ],
            if (loading) ...[
              const SizedBox(width: 12),
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ],
        ),
      );

  Widget _section(String name, List<ContentItem>? items) {
    if (items != null && items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(name, loading: items == null, count: items?.length),
        if (items != null)
          SizedBox(
            height: 250,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) => SizedBox(
                width: 150,
                child: ContentCard(
                  content: items[i],
                  width: 150,
                  onTap: () => navigateByContentType(context, items[i]),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _peopleSection() {
    final people = _people;
    if (people != null && people.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Acteurs et réalisateurs', loading: people == null),
        if (people != null)
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: people.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (context, i) {
                final p = people[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ActorFilmographyScreen(personId: p.id, name: p.name, photoUrl: p.photoUrl),
                    ),
                  ),
                  child: SizedBox(
                    width: 100,
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundColor: Colors.grey.shade800,
                          backgroundImage: CachedNetworkImageProvider(p.photoUrl!),
                        ),
                        const SizedBox(height: 6),
                        Text(p.name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
