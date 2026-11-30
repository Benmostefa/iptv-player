import 'package:another_iptv_player/screens/actor_search_screen.dart';
import 'package:another_iptv_player/services/tmdb_service.dart';
import 'package:another_iptv_player/utils/image_utils.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Fiche d'information d'un film / d'une série qui n'est pas (encore) dans
/// l'abonnement : résumé, date, acteurs, bande-annonce (VF d'abord).
class TmdbInfoScreen extends StatefulWidget {
  final TmdbItem item;
  const TmdbInfoScreen({super.key, required this.item});

  @override
  State<TmdbInfoScreen> createState() => _TmdbInfoScreenState();
}

class _TmdbInfoScreenState extends State<TmdbInfoScreen> {
  late final Future<TmdbDetails?> _details;

  @override
  void initState() {
    super.initState();
    final t = widget.item;
    _details = t.isTv
        ? TmdbService.instance.getTv(tmdbId: '${t.id}', title: t.title)
        : TmdbService.instance.getMovie(tmdbId: '${t.id}', title: t.title);
  }

  String _date(String? d) {
    if (d == null || d.length < 10) return d ?? '';
    return '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
  }

  Future<void> _openTrailer(TmdbDetails? d) async {
    final key = d?.trailerKey;
    final uri = key != null && key.isNotEmpty
        ? Uri.parse('https://www.youtube.com/watch?v=$key')
        : Uri.parse(
            'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${widget.item.title} bande annonce VF')}',
          );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.item;
    final wide = MediaQuery.of(context).size.width > 800;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white),
      body: FutureBuilder<TmdbDetails?>(
        future: _details,
        builder: (context, snap) {
          final d = snap.data;
          final backdrop = d?.backdropUrl ?? t.backdropUrl;
          final poster = d?.posterUrl ?? t.posterUrl;
          final overview = (d?.overview ?? t.overview ?? '').trim();
          return Stack(
            fit: StackFit.expand,
            children: [
              if (backdrop != null) AdaptiveBackdrop(url: backdrop) else const ColoredBox(color: Colors.black),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xF5000000), Color(0xB3000000), Color(0x40000000)],
                  ),
                ),
              ),
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(wide ? 48 : 16, kToolbarHeight + 40, 16, 40),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (wide && poster != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(imageUrl: poster, width: 260, fit: BoxFit.cover),
                        ),
                        const SizedBox(width: 32),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.orange.shade800,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Pas encore dans ton abonnement',
                                style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              d?.title ?? t.title,
                              style: TextStyle(
                                fontSize: wide ? 44 : 28,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 16,
                              runSpacing: 6,
                              children: [
                                if ((d?.releaseDate ?? t.date) != null)
                                  Text(
                                    '${t.isTv ? 'Première diffusion' : 'Sortie'} : ${_date(d?.releaseDate ?? t.date)}',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                if (d != null && d.genres.isNotEmpty)
                                  Text(d.genres.join(', '), style: const TextStyle(color: Colors.white70)),
                                if ((d?.voteCount ?? 0) > 0)
                                  Text(
                                    '★ ${d!.voteAverage.toStringAsFixed(1)} TMDB',
                                    style: const TextStyle(color: Colors.amber),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                              ),
                              onPressed: snap.connectionState == ConnectionState.done
                                  ? () => _openTrailer(d)
                                  : null,
                              icon: const Icon(Icons.play_arrow),
                              label: Text(
                                d?.trailerKey == null
                                    ? 'Chercher la bande-annonce'
                                    : d!.trailerIsLocal
                                        ? 'Bande-annonce (VF)'
                                        : 'Bande-annonce (VO)',
                              ),
                            ),
                            if (overview.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              Text(overview, style: const TextStyle(color: Colors.white, height: 1.5, fontSize: 15)),
                            ],
                            if (d != null && d.directors.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                '${t.isTv ? 'Création' : 'Réalisation'} : ${d.directors.join(', ')}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                            if (d != null && d.cast.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              const Text('Avec', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 120,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: d.cast.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                                  itemBuilder: (context, i) {
                                    final p = d.cast[i];
                                    return InkWell(
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ActorFilmographyScreen(
                                            personId: p.id,
                                            name: p.name,
                                            photoUrl: p.photoUrl,
                                          ),
                                        ),
                                      ),
                                      child: SizedBox(
                                        width: 80,
                                        child: Column(
                                          children: [
                                            CircleAvatar(
                                              radius: 32,
                                              backgroundColor: Colors.grey.shade800,
                                              backgroundImage: p.photoUrl != null
                                                  ? CachedNetworkImageProvider(p.photoUrl!)
                                                  : null,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              p.name,
                                              maxLines: 2,
                                              textAlign: TextAlign.center,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Colors.white, fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
