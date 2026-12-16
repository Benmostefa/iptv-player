import 'package:another_iptv_player/services/match_reminders.dart';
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
  Map<SportEvent, List<LiveStream>> _channels = const {};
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
    final now = DateTime.now();
    final today = ev.where((e) => e.time != null && e.time!.day == now.day && e.time!.month == now.month).toList();
    final ch = await TvData.channelsForMatches(today, widget.sportChannels);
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
    final now = DateTime.now();
    bool isToday(SportEvent e) => e.time == null || (e.time!.year == now.year && e.time!.month == now.month && e.time!.day == now.day);
    final today = events.where(isToday).toList();
    final live = today.where((e) => e.isLive).toList();
    final soon = today.where((e) => !e.isLive && !e.isFinished).toList();
    final done = today.where((e) => e.isFinished).toList().reversed.toList();
    final week = <String, List<SportEvent>>{};
    for (final e in events.where((e) => !isToday(e))) {
      week.putIfAbsent(_dayLabel(e.time!), () => []).add(e);
    }
    var first = true;
    Widget row(SportEvent e) {
      final w = _matchRow(e, autofocus: first);
      first = false;
      return w;
    }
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
                                _dayTitle('Aujourd\'hui · ${_dayLabel(now)}'),
                                if (live.isNotEmpty) _section('EN DIRECT', Colors.redAccent),
                                for (final e in live) row(e),
                                if (soon.isNotEmpty) _section('PROCHAINEMENT', const Color(0xFFB9F35A)),
                                for (final e in soon) row(e),
                                if (done.isNotEmpty) _section('TERMINÉS', Colors.white54),
                                for (final e in done) row(e),
                                if (today.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text('Pas de match aujourd\'hui.', style: TextStyle(color: Colors.white54)),
                                  ),
                                for (final day in week.entries) ...[
                                  _dayTitle(day.key),
                                  for (final e in day.value) row(e),
                                ],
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

  static const _jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  static const _mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre',
      'octobre', 'novembre', 'décembre'];

  String _dayLabel(DateTime d) {
    final n = DateTime.now();
    if (d.year == n.year && d.month == n.month && d.day == n.day) {
      return '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
    }
    final tomorrow = DateTime(n.year, n.month, n.day + 1);
    if (d.year == tomorrow.year && d.month == tomorrow.month && d.day == tomorrow.day) {
      return 'Demain · ${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
    }
    return '${_jours[d.weekday - 1][0].toUpperCase()}${_jours[d.weekday - 1].substring(1)} ${d.day} ${_mois[d.month - 1]}';
  }

  Widget _dayTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 4),
        child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
      );

  MatchReminder _reminderOf(SportEvent e, List<LiveStream> list) => MatchReminder(
        home: e.home.isEmpty ? e.name : e.home,
        away: e.away,
        league: e.league,
        homeBadge: e.homeBadge,
        awayBadge: e.awayBadge,
        start: e.time!,
        end: e.end ?? e.time!.add(const Duration(hours: 2)),
        channels: [for (final l in list) (l.streamId, LiveGrouping.clean(l.name), l.streamIcon)],
      );

  /// Clic sur un match : les chaînes qui le diffusent.
  Future<void> _openMatch(SportEvent e) async {
    final list = _channels[e] ?? const <LiveStream>[];
    final choice = await showDialog<Object>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF161A22),
        title: Text(e.home.isNotEmpty ? '${e.home}  –  ${e.away}' : e.name, style: const TextStyle(color: Colors.white)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${e.league}  ·  ${_hm(e.time)} – ${_hm(e.end)}',
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                Text(
                  _searching
                      ? 'Recherche des chaînes en cours…'
                      : 'Aucune chaîne trouvée dans le guide pour ce match (le guide ne couvre que la journée).',
                  style: const TextStyle(color: Colors.white70),
                )
              else ...[
                const Text('Diffusé sur :', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                for (var i = 0; i < list.length; i++)
                  ListTile(
                    autofocus: i == 0,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: SizedBox(
                      width: 52,
                      height: 34,
                      child: list[i].streamIcon.isEmpty
                          ? const Icon(Icons.live_tv, color: Colors.white54)
                          : CachedNetworkImage(imageUrl: list[i].streamIcon, fit: BoxFit.contain),
                    ),
                    title: Text(LiveGrouping.clean(list[i].name), style: const TextStyle(color: Colors.white)),
                    trailing: const Icon(Icons.play_circle_fill, color: Color(0xFFB9F35A)),
                    onTap: () => Navigator.pop(d, list[i]),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          if (!e.isLive && !e.isFinished && e.time != null)
            StatefulBuilder(builder: (ctx, set) {
              final r = _reminderOf(e, list);
              final booked = MatchReminders.isBooked(r.key);
              return FilledButton.icon(
                onPressed: () async {
                  if (booked) {
                    await MatchReminders.cancel(r.key);
                  } else {
                    final msg = await MatchReminders.book(r);
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(msg)));
                    }
                  }
                  set(() {});
                },
                icon: Icon(booked ? Icons.notifications_off : Icons.notifications_active),
                label: Text(booked ? 'Annuler la réservation' : 'Réserver pour ${_hm(e.time)}'),
              );
            }),
          TextButton(onPressed: () => Navigator.pop(d, 'sport'), child: const Text('Voir toutes les chaînes Sport')),
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Fermer')),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    Navigator.pop(context, choice);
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
    final chs = _channels[e] ?? const <LiveStream>[];
    final ch = chs.isEmpty ? null : chs.first;
    final hasTeams = e.home.isNotEmpty && e.away.isNotEmpty;
    // À venir : 0 - 0 ; en direct / terminé : le score.
    final score = e.homeScore != null && e.awayScore != null ? '${e.homeScore} - ${e.awayScore}' : '0 - 0';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          autofocus: autofocus,
          borderRadius: BorderRadius.circular(18),
          focusColor: Colors.white.withValues(alpha: 0.14),
          onTap: () => _openMatch(e),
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
                      Text(e.isFinished ? 'Terminé' : 'fin ${_hm(e.end)}',
                          style: const TextStyle(color: Colors.white38, fontSize: 11)),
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
                                score,
                                style: TextStyle(
                                  color: e.isLive
                                      ? Colors.redAccent
                                      : (e.isFinished ? Colors.white : Colors.white54),
                                  fontSize: 22,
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
                                chs.length > 1 ? '${LiveGrouping.clean(ch.name)} +${chs.length - 1}' : LiveGrouping.clean(ch.name),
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
                          _searching ? 'Recherche de la chaîne…' : 'Clique pour voir les chaînes',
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
