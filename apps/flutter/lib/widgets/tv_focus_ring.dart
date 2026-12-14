import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Mode TV : dessine un contour blanc autour de l'élément choisi avec la
/// télécommande, et fait défiler la page pour qu'il reste visible.
/// Posé une seule fois autour de toute l'application.
class TvFocusRing extends StatefulWidget {
  final Widget child;
  const TvFocusRing({super.key, required this.child});

  @override
  State<TvFocusRing> createState() => _TvFocusRingState();
}

class _TvFocusRingState extends State<TvFocusRing> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _measure());
  final GlobalKey _stackKey = GlobalKey();
  Rect? _rect;
  FocusNode? _node;
  int _stable = 0;

  /// Suit l'élément quelques instants (défilement, animation), puis s'arrête.
  void _follow() {
    _stable = 0;
    if (_node != null && !_ticker.isActive) _ticker.start();
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
    TvMode.enabled.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    TvMode.enabled.removeListener(_onFocus);
    _ticker.dispose();
    super.dispose();
  }

  void _onFocus() {
    final node = TvMode.isTv ? FocusManager.instance.primaryFocus : null;
    if (node == _node) return;
    _node = node;
    final ctx = node?.context;
    if (ctx != null && _isSmall(ctx)) {
      // Garde l'élément visible (rangées horizontales et page).
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      ).catchError((_) {});
      _follow();
    } else {
      _ticker.stop();
      if (_rect != null) setState(() => _rect = null);
    }
  }

  bool _isSmall(BuildContext ctx) {
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final screen = MediaQuery.maybeSizeOf(context) ?? const Size(1920, 1080);
    final s = box.size;
    // Une page entière n'a pas besoin de contour.
    return s.width * s.height < screen.width * screen.height * 0.45;
  }

  void _measure() {
    final ctx = _node?.context;
    final stack = _stackKey.currentContext?.findRenderObject();
    final box = ctx?.findRenderObject();
    Rect? r;
    if (ctx != null && box is RenderBox && box.attached && box.hasSize && stack is RenderBox) {
      final topLeft = box.localToGlobal(Offset.zero, ancestor: stack);
      r = topLeft & box.size;
    }
    if (r != _rect) {
      _stable = 0;
      setState(() => _rect = r);
    } else if (++_stable > 30) {
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _rect;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        if (_node != null) _follow();
        return false;
      },
      child: Stack(
      key: _stackKey,
      children: [
        widget.child,
        if (r != null)
          Positioned.fromRect(
            rect: r.inflate(3),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x88FFFFFF), blurRadius: 14)],
                ),
              ),
            ),
          ),
      ],
    ),
    );
  }
}
