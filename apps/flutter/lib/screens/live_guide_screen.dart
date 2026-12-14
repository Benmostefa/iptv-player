import 'dart:async';

import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/services/live_grouping.dart';
import 'package:another_iptv_player/services/tv_data_service.dart';
import 'package:another_iptv_player/utils/mouse_navigation.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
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

/// Guide des programmes en grille (ligne du temps) : chaînes à gauche,
/// programmes placés selon l'heure, trait « maintenant », détails en haut.
class LiveGuideScreen extends StatefulWidget {
  final String title;
  final List<LiveStream> channels;
  const LiveGuideScreen({super.key, required this.title, required this.channels});

  @override
  State<LiveGuideScreen> createState() => _LiveGuideScreenState();
}

class _LiveGuideScreenState extends State<LiveGuideScreen> {
  static const _ppm = 5.0; // pixels par minute (30 min = 150 px)
  static const _chanW = 210.0;
  static const _rowH = 74.0;
  static const _accent = Color(0xFF34D399);

  late final DateTime _start;
  late final DateTime _end;
  double _h = 0; // décalage horizontal en pixels
  double _viewW = 800;
  final Map<String, List<EpgProgram>> _progs = {};
  (LiveStream, EpgProgram)? _focused;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day, now.hour).subtract(const Duration(hours: 3));
    _end = _start.add(const Duration(hours: 30));
    _h = (now.difference(_start).inMinutes - 30) * _ppm;
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  double _x(DateTime t) => t.difference(_start).inSeconds / 60 * _ppm;
  double get _total => _x(_end);

  void _scrollTo(double h) {
    setState(() => _h = h.clamp(0.0, (_total - _viewW + 40).clamp(0.0, double.infinity)));
  }

  void _load(LiveStream l) {
    if (_progs.containsKey(l.streamId)) return;
    _progs[l.streamId] = const [];
    TvData.programs(l.streamId).then((p) {
      if (mounted) setState(() => _progs[l.streamId] = p.isEmpty ? const [] : p);
    });
  }

  void _tap(LiveStream l, EpgProgram p) {
    if (p.isNow) {
      Navigator.pop(context, GuideChoice(l));
    } else if (p.isPast) {
      if (!p.hasArchive) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pas de replay pour cette chaîne.')));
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

  String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final f = _focused;
    final nowX = _x(DateTime.now()) - _h;
    return Scaffold(
      backgroundColor: const Color(0xFF101114),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête : titre + programme sélectionné.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 24, 6),
              child: Row(
                children: [
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back, color: Colors.white)),
                  const SizedBox(width: 6),
                  Text('Guide des programmes',
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 14),
                  Text(widget.title, style: const TextStyle(color: Colors.white54, fontSize: 16)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Plus tôt',
                    onPressed: () => _scrollTo(_h - 300),
                    icon: const Icon(Icons.chevron_left, color: Colors.white),
                  ),
                  TextButton(
                    onPressed: () => _scrollTo((DateTime.now().difference(_start).inMinutes - 30) * _ppm),
                    child: const Text('Maintenant', style: TextStyle(color: _accent, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    tooltip: 'Plus tard',
                    onPressed: () => _scrollTo(_h + 300),
                    icon: const Icon(Icons.chevron_right, color: Colors.white),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 96,
              margin: const EdgeInsets.fromLTRB(24, 0, 24, 10),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
              ),
              child: f == null
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Choisis un programme : en direct, replay ou rappel.',
                          style: TextStyle(color: Colors.white54)),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (f.$2.isNow)
                              Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: Colors.pinkAccent, borderRadius: BorderRadius.circular(6)),
                                child: const Text('EN DIRECT',
                                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                            Flexible(
                              child: Text(f.$2.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 12),
                            Text('${f.$2.hours}  ·  ${LiveGrouping.clean(f.$1.name)}',
                                style: const TextStyle(color: Colors.white60)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Text(
                            f.$2.description.isEmpty ? ' ' : f.$2.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, c) {
                _viewW = c.maxWidth - _chanW;
                return Listener(
                  onPointerSignal: (ev) {
                    if (ev is PointerScrollEvent && ev.scrollDelta.dx != 0) _scrollTo(_h + ev.scrollDelta.dx);
                  },
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => _scrollTo(_h - d.delta.dx),
                    child: Stack(
                      children: [
                        Column(
                          children: [
                            _ruler(),
                            Expanded(
                              child: ListView.builder(
                                itemCount: widget.channels.length,
                                itemExtent: _rowH,
                                itemBuilder: (_, i) => _row(widget.channels[i], i == 0),
                              ),
                            ),
                          ],
                        ),
                        // Trait « maintenant ».
                        if (nowX >= 0 && nowX <= _viewW)
                          Positioned(
                            left: _chanW + nowX,
                            top: 22,
                            bottom: 0,
                            child: IgnorePointer(child: Container(width: 2, color: _accent)),
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ruler() {
    final marks = <Widget>[];
    var t = _start;
    while (t.isBefore(_end)) {
      final x = _x(t) - _h;
      if (x > -160 && x < _viewW + 10) {
        marks.add(Positioned(
          left: x,
          top: 0,
          child: Text(_hm(t), style: const TextStyle(color: Colors.white54, fontSize: 13)),
        ));
      }
      t = t.add(const Duration(minutes: 30));
    }
    final nowX = _x(DateTime.now()) - _h;
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          SizedBox(
            width: _chanW,
            child: Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Text('Aujourd\'hui', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: Stack(
                children: [
                  ...marks,
                  if (nowX >= 0 && nowX <= _viewW)
                    Positioned(
                      left: (nowX - 24).clamp(0.0, _viewW),
                      top: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                        decoration: BoxDecoration(color: _accent, borderRadius: BorderRadius.circular(8)),
                        child: Text(_hm(DateTime.now()),
                            style: const TextStyle(color: Colors.black, fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(LiveStream l, bool first) {
    _load(l);
    final progs = _progs[l.streamId] ?? const [];
    final logo = l.streamIcon.isNotEmpty ? l.streamIcon : (TvData.logoFor(l.name) ?? '');
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06)))),
      child: Row(
        children: [
          SizedBox(
            width: _chanW,
            child: Padding(
              padding: const EdgeInsets.only(left: 24, right: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 54,
                    height: 40,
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
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: progs.isEmpty
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Text('Pas de programme fourni', style: TextStyle(color: Colors.white24)),
                      ),
                    )
                  : Stack(
                      children: [
                        for (final p in progs)
                          if (_x(p.end) - _h > -40 && _x(p.start) - _h < _viewW + 40) _cell(l, p, first),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(LiveStream l, EpgProgram p, bool firstRow) {
    final left = _x(p.start) - _h;
    final width = (_x(p.end) - _x(p.start) - 4).clamp(24.0, double.infinity);
    final focused = _focused != null && _focused!.$1.streamId == l.streamId && _focused!.$2 == p;
    final reminded = GuideReminders.has(l, p);
    final bg = focused
        ? Colors.white
        : p.isNow
            ? const Color(0xFF2B3A67)
            : p.isPast
                ? const Color(0xFF17191E)
                : const Color(0xFF22252C);
    final fg = focused ? Colors.black : (p.isPast && !p.hasArchive ? Colors.white38 : Colors.white);
    return Positioned(
      left: left,
      top: 6,
      bottom: 6,
      width: width,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          autofocus: firstRow && p.isNow,
          borderRadius: BorderRadius.circular(10),
          focusColor: Colors.transparent,
          onFocusChange: (on) {
            if (!on) return;
            setState(() => _focused = (l, p));
            // Garder le programme visible.
            final x = _x(p.start) - _h;
            if (x < 0 || x > _viewW - 160) _scrollTo(_x(p.start) - 60);
          },
          onHover: (on) {
            if (on) setState(() => _focused = (l, p));
          },
          onTap: () => _tap(l, p),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    if (p.isNow)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.circle, size: 8, color: Colors.redAccent),
                      ),
                    if (p.isPast && p.hasArchive)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(Icons.history, size: 13, color: fg),
                      ),
                    if (reminded)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(Icons.notifications_active, size: 13, color: focused ? Colors.black : Colors.amber),
                      ),
                    Expanded(
                      child: Text(p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  p.isNow ? '${p.end.difference(DateTime.now()).inMinutes} min restantes' : p.hours,
                  maxLines: 1,
                  style: TextStyle(color: focused ? Colors.black54 : Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
