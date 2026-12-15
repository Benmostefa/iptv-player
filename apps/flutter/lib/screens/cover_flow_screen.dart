import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/services/event_bus.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// « Cover Flow » : les affiches défilent en grand, en 3D, sur la télé ou
/// le PC. ◀ ▶ pour défiler, ▲ ▼ pour changer de liste, OK pour ouvrir.
/// Se pilote aussi depuis la télécommande du téléphone.
class CoverFlowScreen extends StatefulWidget {
  const CoverFlowScreen({super.key});

  static _CoverFlowScreenState? _state;

  /// Affiché à l'écran (pas caché sous la fiche d'un film).
  static bool get isOpen {
    final s = _state;
    return s != null && s.mounted && (ModalRoute.of(s.context)?.isCurrent ?? false);
  }

  @override
  State<CoverFlowScreen> createState() => _CoverFlowScreenState();
}

class _Source {
  final String label;
  final Future<List<DiscoveryEntry>> Function() load;
  List<DiscoveryEntry>? items;
  _Source(this.label, this.load);
}

class _CoverFlowScreenState extends State<CoverFlowScreen> {
  final _focus = FocusNode(debugLabel: 'cover-flow');
  StreamSubscription<String>? _remote;
  late final List<_Source> _sources = [
    _Source('Films du moment', () => DiscoveryService.trendingWeek(false)),
    _Source('Séries du moment', () => DiscoveryService.trendingWeek(true)),
    _Source('Films les mieux notés', () => DiscoveryService.topRated(false)),
    _Source('Séries les mieux notées', () => DiscoveryService.topRated(true)),
  ];
  int _source = 0;
  double _pos = 0; // position animée (index fractionnaire)
  int _index = 0;
  Timer? _anim;
  String? _error;

  List<DiscoveryEntry> get _items => _sources[_source].items ?? const [];

  @override
  void initState() {
    super.initState();
    CoverFlowScreen._state = this;
    _remote = EventBus().on<String>('remote_coverflow').listen(_onRemote);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    if (CoverFlowScreen._state == this) CoverFlowScreen._state = null;
    _remote?.cancel();
    _anim?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = _sources[_source];
    if (s.items != null) return;
    try {
      final list = await s.load();
      s.items = [for (final e in list) if (e.item != null && (e.tmdb.posterUrl ?? '').isNotEmpty) e];
      _error = s.items!.isEmpty ? 'Aucun titre de cette liste chez ton fournisseur.' : null;
    } catch (e) {
      s.items = const [];
      _error = 'Liste indisponible (clé TMDB dans Réglages ?).';
    }
    if (mounted) setState(() {});
  }

  void _goTo(int i) {
    final n = _items.length;
    if (n == 0) return;
    _index = i.clamp(0, n - 1);
    _anim?.cancel();
    // Glissement doux vers la nouvelle affiche.
    _anim = Timer.periodic(const Duration(milliseconds: 16), (t) {
      final d = _index - _pos;
      if (d.abs() < 0.01) {
        _pos = _index.toDouble();
        t.cancel();
      } else {
        _pos += d * 0.22;
      }
      if (mounted) setState(() {});
    });
  }

  void _switchSource(int delta) {
    setState(() {
      _source = (_source + delta) % _sources.length;
      if (_source < 0) _source += _sources.length;
      _index = 0;
      _pos = 0;
      _error = null;
    });
    _load();
  }

  void _open() {
    final i = _items.isEmpty ? null : _items[_index].item;
    if (i != null) navigateByContentType(context, i);
  }

  void _onRemote(String k) {
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    switch (k) {
      case 'left':
        _goTo(_index - 1);
      case 'right':
        _goTo(_index + 1);
      case 'up':
        _switchSource(-1);
      case 'down':
        _switchSource(1);
      case 'ok':
        _open();
      case 'back':
        Navigator.of(context).maybePop();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft) {
      _goTo(_index - 1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _goTo(_index + 1);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _switchSource(-1);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _switchSource(1);
    } else if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.numpadEnter) {
      _open();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final items = _items;
    final cur = items.isEmpty ? null : items[_index.clamp(0, items.length - 1)];
    final cardH = size.height * 0.52;
    final cardW = cardH * 2 / 3;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        child: Listener(
          onPointerSignal: (s) {
            if (s is PointerScrollEvent) _goTo(_index + (s.scrollDelta.dy + s.scrollDelta.dx > 0 ? 1 : -1));
          },
          child: GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 100) _goTo(_index + (v < 0 ? 1 : -1) * (v.abs() > 1500 ? 3 : 1));
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Fond : l'image du film sélectionné, floutée.
                if (cur != null && (cur.tmdb.backdropUrl ?? cur.tmdb.posterUrl) != null)
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 500),
                    child: ImageFiltered(
                      key: ValueKey(cur.tmdb.id),
                      imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: CachedNetworkImage(
                        imageUrl: (cur.tmdb.backdropUrl ?? cur.tmdb.posterUrl)!,
                        fit: BoxFit.cover,
                        color: Colors.black.withValues(alpha: 0.55),
                        colorBlendMode: BlendMode.darken,
                      ),
                    ),
                  ),
                // Les affiches en 3D (les plus éloignées dessinées d'abord).
                if (items.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: size.height * 0.12,
                    height: cardH * 1.25,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final i in _drawOrder(items.length)) _cover(items[i], i, cardW, cardH, size.width),
                      ],
                    ),
                  ),
                // Titre, liste et infos.
                Positioned(
                  top: 22,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: () => _switchSource(-1),
                        icon: const Icon(Icons.keyboard_arrow_up, color: Colors.white70),
                      ),
                      Text(_sources[_source].label,
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                      IconButton(
                        onPressed: () => _switchSource(1),
                        icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 18,
                  left: 18,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                ),
                if (cur != null)
                  Positioned(
                    left: size.width * 0.15,
                    right: size.width * 0.15,
                    bottom: size.height * 0.05,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(cur.tmdb.title,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (cur.tmdb.year != null) cur.tmdb.year!,
                            if (cur.tmdb.vote > 0) '★ ${cur.tmdb.vote.toStringAsFixed(1)}',
                            '${_index + 1} / ${items.length}',
                          ].join('   ·   '),
                          style: const TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                        if ((cur.tmdb.overview ?? '').isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(cur.tmdb.overview!,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white60, fontSize: 14)),
                        ],
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _open,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Ouvrir'),
                        ),
                      ],
                    ),
                  )
                else
                  Center(
                    child: _error != null
                        ? Text(_error!, style: const TextStyle(color: Colors.white70))
                        : const CircularProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Indices visibles, du plus éloigné au plus proche du centre.
  List<int> _drawOrder(int n) {
    final c = _pos.round();
    final out = [for (var i = math.max(0, c - 6); i <= math.min(n - 1, c + 6); i++) i];
    out.sort((a, b) => (b - _pos).abs().compareTo((a - _pos).abs()));
    return out;
  }

  Widget _cover(DiscoveryEntry e, int i, double w, double h, double screenW) {
    final d = i - _pos; // décalage par rapport au centre
    final side = d.clamp(-1.0, 1.0);
    final dx = d.abs() < 1 ? d * w * 0.75 : side * w * 0.75 + (d - side) * w * 0.38;
    final scale = 1.0 - math.min(d.abs(), 1.0) * 0.18;
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..translate(dx)
      ..rotateY(-side * 0.95)
      ..scale(scale);
    final selected = d.abs() < 0.5;
    return Transform(
      alignment: Alignment.center,
      transform: m,
      child: GestureDetector(
        onTap: () => selected ? _open() : _goTo(i),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: w,
              height: h,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: selected ? Border.all(color: Colors.white, width: 3) : null,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 24, offset: const Offset(0, 10)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: CachedNetworkImage(imageUrl: e.tmdb.posterUrl!, fit: BoxFit.cover),
            ),
            // Reflet sous l'affiche.
            SizedBox(
              width: w,
              height: h * 0.22,
              child: ShaderMask(
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white.withValues(alpha: 0.35), Colors.transparent],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: Transform.flip(
                  flipY: true,
                  child: CachedNetworkImage(
                    imageUrl: e.tmdb.posterUrl!,
                    fit: BoxFit.cover,
                    alignment: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
