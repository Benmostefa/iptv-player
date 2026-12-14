import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/services/live_grouping.dart';
import 'package:another_iptv_player/services/tv_data_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Matchs du jour : équipes et logos, heure, et la chaîne qui les diffuse.
/// Renvoie la chaîne choisie (ou null).
class MatchesScreen extends StatefulWidget {
  final List<LiveStream> sportChannels;
  const MatchesScreen({super.key, required this.sportChannels});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  List<SportEvent>? _events;
  Map<SportEvent, LiveStream> _channels = const {};
  bool _searching = true;
  String _sport = 'Tous';

  static const _sports = {
    'Tous': Icons.apps,
    'Soccer': Icons.sports_soccer,
    'Basketball': Icons.sports_basketball,
    'Fighting': Icons.sports_mma,
    'Motorsport': Icons.sports_motorsports,
    'Tennis': Icons.sports_tennis,
    'Rugby': Icons.sports_rugby,
  };
  static const _labels = {
    'Tous': 'Tous',
    'Soccer': 'Football',
    'Basketball': 'Basket',
    'Fighting': 'Combat',
    'Motorsport': 'Auto / Moto',
    'Tennis': 'Tennis',
    'Rugby': 'Rugby',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ev = await TvData.sportToday();
    if (!mounted) return;
    setState(() => _events = ev);
    final ch = await TvData.channelsForMatches(ev, widget.sportChannels);
    if (!mounted) return;
    setState(() {
      _channels = ch;
      _searching = false;
    });
  }

  String _hm(DateTime? t) =>
      t == null ? '--:--' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Widget _badge(String url, double size) {
    if (url.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Colors.white10, shape: BoxShape.circle),
        child: Icon(Icons.shield_outlined, color: Colors.white38, size: size * 0.55),
      );
    }
    return CachedNetworkImage(
      imageUrl: '$url/tiny',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorWidget: (_, __, ___) => CachedNetworkImage(imageUrl: url, width: size, height: size, fit: BoxFit.contain),
    );
  }

  @override
  Widget build(BuildContext context) {
    final events = (_events ?? const <SportEvent>[]).where((e) => _sport == 'Tous' || e.sport == _sport).toList();
    final live = events.where((e) => e.isLive).toList();
    final later = events.where((e) => !e.isLive).toList();
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E14),
      body: Stack(
        children: [
          // Fond : léger dégradé coloré.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.8, -0.9),
                  radius: 1.4,
                  colors: [const Color(0xFF2A1F5C).withValues(alpha: 0.9), const Color(0xFF0B0E14)],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 24, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.emoji_events, color: Colors.amber, size: 30),
                      const SizedBox(width: 10),
                      const Text('Matchs du jour',
                          style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (_searching && _events != null)
                        const Row(
                          children: [
                            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 8),
                            Text('Recherche des chaînes…', style: TextStyle(color: Colors.white54)),
                          ],
                        ),
                    ],
                  ),
                ),
                // Sports
                SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                    children: [
                      for (final s in _sports.keys)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: ChoiceChip(
                            avatar: Icon(_sports[s], size: 18, color: _sport == s ? Colors.black : Colors.white70),
                            label: Text(_labels[s]!),
                            selected: _sport == s,
                            showCheckmark: false,
                            selectedColor: const Color(0xFFB9F35A),
                            backgroundColor: Colors.white.withValues(alpha: 0.06),
                            labelStyle: TextStyle(
                              color: _sport == s ? Colors.black : Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                            side: BorderSide.none,
                            onSelected: (_) => setState(() => _sport = s),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _events == null
                      ? const Center(child: CircularProgressIndicator())
                      : events.isEmpty
                          ? const Center(
                              child: Text('Aucun match trouvé aujourd\'hui.', style: TextStyle(color: Colors.white54)),
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                              children: [
                                if (live.isNotEmpty) _section('EN DIRECT', Colors.redAccent),
                                for (var i = 0; i < live.length; i++) _matchRow(live[i], autofocus: i == 0),
                                if (later.isNotEmpty) _section('AUJOURD\'HUI', Colors.white70),
                                for (var i = 0; i < later.length; i++) _matchRow(later[i], autofocus: live.isEmpty && i == 0),
                              ],
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String t, Color c) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(
          children: [
            Text(t, style: TextStyle(color: c, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            const SizedBox(width: 12),
            Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.12))),
          ],
        ),
      );

  Widget _matchRow(SportEvent e, {bool autofocus = false}) {
    final ch = _channels[e];
    final hasTeams = e.home.isNotEmpty && e.away.isNotEmpty;
    final score = e.homeScore != null && e.awayScore != null ? '${e.homeScore} - ${e.awayScore}' : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          autofocus: autofocus,
          borderRadius: BorderRadius.circular(18),
          focusColor: Colors.white.withValues(alpha: 0.14),
          onTap: ch == null ? null : () => Navigator.pop(context, ch),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                // Heure / EN DIRECT
                SizedBox(
                  width: 86,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (e.isLive)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(6)),
                          child: const Text('LIVE',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                        ),
                      Text(_hm(e.time),
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                // Équipes
                Expanded(
                  child: hasTeams
                      ? Row(
                          children: [
                            Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Flexible(
                                    child: Text(e.home,
                                        textAlign: TextAlign.right,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                                  ),
                                  const SizedBox(width: 10),
                                  _badge(e.homeBadge, 40),
                                ],
                              ),
                            ),
                            Container(
                              width: 78,
                              alignment: Alignment.center,
                              child: Text(
                                score ?? 'VS',
                                style: TextStyle(
                                  color: score != null ? Colors.white : Colors.white54,
                                  fontSize: score != null ? 22 : 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Row(
                                children: [
                                  _badge(e.awayBadge, 40),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(e.away,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Text(e.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 16),
                // Compétition + chaîne
                SizedBox(
                  width: 250,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (e.badge.isNotEmpty) ...[_badge(e.badge, 18), const SizedBox(width: 6)],
                          Expanded(
                            child: Text(e.league,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white60, fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (ch != null)
                        Row(
                          children: [
                            if (ch.streamIcon.isNotEmpty)
                              CachedNetworkImage(imageUrl: ch.streamIcon, width: 34, height: 22, fit: BoxFit.contain),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                LiveGrouping.clean(ch.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFB9F35A), fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Icon(Icons.play_circle_fill, color: Color(0xFFB9F35A)),
                          ],
                        )
                      else
                        Text(
                          _searching ? 'Recherche de la chaîne…' : 'Chaîne non trouvée dans le guide',
                          style: const TextStyle(color: Colors.white38, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
