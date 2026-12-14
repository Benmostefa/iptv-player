import 'dart:async';

import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/services/live_grouping.dart';
import 'package:another_iptv_player/services/tv_data_service.dart';
import 'package:another_iptv_player/utils/mouse_navigation.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Ce que le guide demande à la TV : regarder une chaîne, ou un replay.
class GuideChoice {
  final LiveStream stream;
  final String? replayUrl;
  final String? replayTitle;
  const GuideChoice(this.stream, {this.replayUrl, this.replayTitle});
}

/// Rappels « me prévenir » (tant que l'application est ouverte).
class GuideReminders {
  GuideReminders._();

  static final Map<String, (LiveStream, EpgProgram)> _items = {};
  static Timer? _timer;

  /// Appelé quand un programme rappelé commence.
  static void Function(LiveStream stream)? onWatch;

  static String _key(LiveStream l, EpgProgram p) => '${l.streamId}|${p.start.millisecondsSinceEpoch}';
  static bool has(LiveStream l, EpgProgram p) => _items.containsKey(_key(l, p));

  static bool toggle(LiveStream l, EpgProgram p) {
    final k = _key(l, p);
    if (_items.remove(k) != null) return false;
    _items[k] = (l, p);
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => _check());
    return true;
  }

  static void _check() {
    final now = DateTime.now();
    final due = _items.entries.where((e) => !e.value.$2.start.isAfter(now.add(const Duration(minutes: 1)))).toList();
    for (final e in due) {
      _items.remove(e.key);
      final (l, p) = e.value;
      final ctx = appNavigatorKey.currentContext;
      if (ctx == null) continue;
      showDialog<void>(
        context: ctx,
        builder: (d) => AlertDialog(
          icon: const Icon(Icons.notifications_active, size: 34),
          title: Text('« ${p.title} » commence'),
          content: Text('Sur ${LiveGrouping.clean(l.name)} à ${p.hours.split('–').first}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Plus tard')),
            FilledButton(
              autofocus: true,
              onPressed: () {
                Navigator.pop(d);
                onWatch?.call(l);
              },
              child: const Text('Regarder'),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

/// Guide des programmes du bouquet : en direct, replay, rappels.
class LiveGuideScreen extends StatelessWidget {
  final String title;
  final List<LiveStream> channels;
  const LiveGuideScreen({super.key, required this.title, required this.channels});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1117),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1117),
        foregroundColor: Colors.white,
        title: Text('Guide des programmes · $title'),
      ),
      body: channels.isEmpty
          ? const Center(child: Text('Aucune chaîne.', style: TextStyle(color: Colors.white60)))
          : ListView.builder(
              itemCount: channels.length,
              itemExtent: 112,
              itemBuilder: (_, i) => _GuideRow(stream: channels[i], first: i == 0),
            ),
    );
  }
}

class _GuideRow extends StatefulWidget {
  final LiveStream stream;
  final bool first;
  const _GuideRow({required this.stream, required this.first});

  @override
  State<_GuideRow> createState() => _GuideRowState();
}

class _GuideRowState extends State<_GuideRow> {
  final _scroll = ScrollController();
  List<EpgProgram>? _programs;

  @override
  void initState() {
    super.initState();
    TvData.programs(widget.stream.streamId).then((p) {
      if (!mounted) return;
      setState(() => _programs = p);
      // Se placer sur le programme en cours.
      final i = p.indexWhere((x) => x.isNow);
      if (i > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo((i * 232.0).clamp(0.0, _scroll.position.maxScrollExtent));
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _tap(EpgProgram p) {
    final l = widget.stream;
    if (p.isNow) {
      Navigator.pop(context, GuideChoice(l));
    } else if (p.isPast) {
      if (!p.hasArchive) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pas de replay pour cette chaîne.')),
        );
        return;
      }
      Navigator.pop(context, GuideChoice(l, replayUrl: TvData.replayUrl(l, p), replayTitle: p.title));
    } else {
      final on = GuideReminders.toggle(l, p);
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(on ? 'Rappel à ${p.hours.split('–').first} pour « ${p.title} »' : 'Rappel retiré'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.stream;
    final logo = l.streamIcon.isNotEmpty ? l.streamIcon : (TvData.logoFor(l.name) ?? '');
    final progs = _programs;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      child: Row(
        children: [
          SizedBox(
            width: 170,
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  height: 52,
                  child: logo.isEmpty
                      ? const Icon(Icons.live_tv, color: Colors.white38)
                      : CachedNetworkImage(
                          imageUrl: logo,
                          fit: BoxFit.contain,
                          errorWidget: (_, __, ___) => const Icon(Icons.live_tv, color: Colors.white38),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    LiveGrouping.clean(l.name).isEmpty ? l.name : LiveGrouping.clean(l.name),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: progs == null
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : progs.isEmpty
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Pas de programme fourni pour cette chaîne.', style: TextStyle(color: Colors.white38)),
                      )
                    : ListView.separated(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        itemCount: progs.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final p = progs[i];
                          final reminded = GuideReminders.has(l, p);
                          final color = p.isNow
                              ? const Color(0xFF3A2D7A)
                              : p.isPast
                                  ? const Color(0xFF161A22)
                                  : const Color(0xFF1E2430);
                          String tag;
                          IconData icon;
                          if (p.isNow) {
                            tag = 'En direct';
                            icon = Icons.play_circle_fill;
                          } else if (p.isPast) {
                            tag = p.hasArchive ? 'Replay' : 'Terminé';
                            icon = p.hasArchive ? Icons.history : Icons.block;
                          } else {
                            tag = reminded ? 'Rappel activé' : 'Me prévenir';
                            icon = reminded ? Icons.notifications_active : Icons.notifications_none;
                          }
                          final progress = p.isNow
                              ? DateTime.now().difference(p.start).inSeconds / p.end.difference(p.start).inSeconds
                              : null;
                          return SizedBox(
                            width: 224,
                            child: Material(
                              color: color,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                autofocus: widget.first && p.isNow,
                                borderRadius: BorderRadius.circular(12),
                                focusColor: Colors.white24,
                                onTap: () => _tap(p),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.hours, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                                      const SizedBox(height: 2),
                                      Expanded(
                                        child: Text(
                                          p.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.isPast && !p.hasArchive ? Colors.white38 : Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (progress != null)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child: LinearProgressIndicator(
                                            value: progress.clamp(0.0, 1.0),
                                            minHeight: 3,
                                            color: Colors.redAccent,
                                            backgroundColor: Colors.white12,
                                          ),
                                        ),
                                      Row(
                                        children: [
                                          Icon(icon, size: 14, color: Colors.white70),
                                          const SizedBox(width: 4),
                                          Text(tag, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
