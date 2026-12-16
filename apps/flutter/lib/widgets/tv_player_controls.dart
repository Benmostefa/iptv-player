import 'dart:async';

import 'package:another_iptv_player/services/event_bus.dart';
import 'package:another_iptv_player/services/remote_control.dart';
import 'package:another_iptv_player/widgets/playback_extras_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

/// Lecteur à la télécommande (mode TV) :
/// OK = pause / lecture, ← → = reculer / avancer de 10 s,
/// ↑ ↓ = chaîne suivante / précédente (TV en direct),
/// ↓ ou Menu = langue audio et sous-titres (films, séries).
/// Un bandeau (titre, progression) s'affiche à chaque touche.
class TvPlayerKeys extends StatefulWidget {
  final Player player;
  final bool isLive;
  final String Function() title;
  final void Function(int delta) onChannel;
  final Widget child;

  /// Touches de la télécommande de la télé (mode TV). Sinon, seules les
  /// commandes du téléphone sont reçues.
  final bool keys;

  /// Lecteur ouvert : la télécommande du téléphone lui envoie ses touches.
  static final Set<_TvPlayerKeysState> _states = {};

  /// Lecteur affiché à l'écran (pas caché sous une autre page).
  static bool get isOpen => _states.any((s) => s._onScreen);

  const TvPlayerKeys({
    this.keys = true,
    super.key,
    required this.player,
    required this.isLive,
    required this.title,
    required this.onChannel,
    required this.child,
  });

  @override
  State<TvPlayerKeys> createState() => _TvPlayerKeysState();
}

class _TvPlayerKeysState extends State<TvPlayerKeys> {
  final _focus = FocusNode(debugLabel: 'tv-player');
  bool _osd = false;
  Timer? _hide;
  double? _beforeMute;
  bool _showVolume = false;
  StreamSubscription? _remote;

  @override
  void initState() {
    super.initState();
    // Commandes venues de la télécommande du téléphone.
    TvPlayerKeys._states.add(this);
    RemoteControlServer.stateProviders.add(_remoteState);
    _remote = EventBus().on<String>('remote_player').listen(_onRemote);
    if (widget.keys) WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    TvPlayerKeys._states.remove(this);
    RemoteControlServer.stateProviders.remove(_remoteState);
    _hide?.cancel();
    _remote?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _show() {
    _hide?.cancel();
    if (!_osd) setState(() => _osd = true);
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _osd = false);
    });
  }

  void _seek(int seconds) {
    if (widget.isLive) return;
    final p = widget.player.state;
    var to = p.position + Duration(seconds: seconds);
    if (to < Duration.zero) to = Duration.zero;
    if (p.duration > Duration.zero && to > p.duration) to = p.duration - const Duration(seconds: 1);
    widget.player.seek(to);
  }

  void _next(int delta) {
    if (widget.isLive) {
      widget.onChannel(delta);
    } else if (delta > 0) {
      widget.player.next();
    } else {
      widget.player.previous();
    }
  }

  void _volume(double delta) {
    final v = (widget.player.state.volume + delta).clamp(0.0, 100.0);
    widget.player.setVolume(v);
    if (v > 0) _beforeMute = null;
  }

  /// À l'écran : sa page est au-dessus, ou bien il est passé en plein écran
  /// (le plein écran du lecteur ouvre une page à part, par-dessus).
  bool get _onScreen {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) return true;
    return route.isActive && RemoteRoutes.videoFullscreen;
  }

  Map<String, dynamic>? _remoteState() {
    if (!_onScreen) return null;
    final vol = widget.player.state.volume.round();
    return {
      'player': true,
      'live': widget.isLive,
      'playing': widget.player.state.playing,
      'volume': vol,
      'muted': vol == 0,
      'title': widget.title(),
      'pos': widget.player.state.position.inSeconds,
      'dur': widget.player.state.duration.inSeconds,
      'fav': false,
      'canFav': false,
    };
  }

  void _onRemote(String cmd) {
    if (!_onScreen) return;
    _showVolume = cmd.startsWith('vol') || cmd == 'mute';
    switch (cmd) {
      case 'vol+':
        _volume(10);
        _show();
        return;
      case 'vol-':
        _volume(-10);
        _show();
        return;
      case 'mute':
        final before = _beforeMute;
        if (before != null) {
          widget.player.setVolume(before);
          _beforeMute = null;
        } else {
          _beforeMute = widget.player.state.volume;
          widget.player.setVolume(0);
        }
        _show();
        return;
      case 'ch+':
        _next(1);
        _show();
        return;
      case 'ch-':
        _next(-1);
        _show();
        return;
    }
    final key = remoteKeys[cmd];
    if (key != null) {
      _handle(key, true);
      return;
    }
    switch (cmd) {
      case 'playpause':
        widget.player.playOrPause();
      case 'forward':
        _seek(30);
      case 'rewind':
        _seek(-10);
      case 'next':
        _next(1);
      case 'previous':
        _next(-1);
      case 'tracks':
        _openTracks();
    }
    _show();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    return _handle(e.logicalKey, e is KeyDownEvent);
  }

  /// Touche de la télécommande du téléphone, quand le lecteur est affiché.
  static const remoteKeys = {
    'up': LogicalKeyboardKey.arrowUp,
    'down': LogicalKeyboardKey.arrowDown,
    'left': LogicalKeyboardKey.arrowLeft,
    'right': LogicalKeyboardKey.arrowRight,
    'ok': LogicalKeyboardKey.select,
    'menu': LogicalKeyboardKey.contextMenu,
  };

  KeyEventResult _handle(LogicalKeyboardKey k, bool down) {
    _showVolume = false;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.gameButtonA ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.mediaPlayPause) {
      if (down) widget.player.playOrPause();
    } else if (k == LogicalKeyboardKey.mediaPlay) {
      widget.player.play();
    } else if (k == LogicalKeyboardKey.mediaPause) {
      widget.player.pause();
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) {
      if (widget.isLive) return KeyEventResult.ignored;
      _seek(10);
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind) {
      if (widget.isLive) return KeyEventResult.ignored;
      _seek(-10);
    } else if (k == LogicalKeyboardKey.channelUp || (widget.isLive && k == LogicalKeyboardKey.arrowUp)) {
      if (down) widget.onChannel(1);
    } else if (k == LogicalKeyboardKey.channelDown || (widget.isLive && k == LogicalKeyboardKey.arrowDown)) {
      if (down) widget.onChannel(-1);
    } else if (k == LogicalKeyboardKey.mediaTrackNext) {
      if (down) _next(1);
    } else if (k == LogicalKeyboardKey.mediaTrackPrevious) {
      if (down) _next(-1);
    } else if (k == LogicalKeyboardKey.contextMenu || (!widget.isLive && k == LogicalKeyboardKey.arrowDown)) {
      if (down) _openTracks();
    } else if (k == LogicalKeyboardKey.arrowUp) {
      // Juste afficher le bandeau.
    } else {
      return KeyEventResult.ignored;
    }
    _show();
    return KeyEventResult.handled;
  }

  Future<void> _openTracks() async {
    await showDialog<void>(context: context, builder: (_) => _TracksDialog(player: widget.player, isLive: widget.isLive));
    if (mounted) _focus.requestFocus();
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: widget.keys,
      canRequestFocus: widget.keys,
      onKeyEvent: widget.keys ? _onKey : null,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _osd ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(40, 40, 40, 28),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                  child: StreamBuilder<Duration>(
                    stream: widget.player.stream.position,
                    builder: (context, _) {
                      final st = widget.player.state;
                      final total = st.duration;
                      final pos = st.position;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Icon(st.playing ? Icons.play_arrow : Icons.pause, color: Colors.white, size: 30),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget.title(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (_showVolume)
                                Text(
                                  st.volume <= 0 ? '🔇 Muet' : '🔊 ${st.volume.round()} %',
                                  style: const TextStyle(color: Colors.white, fontSize: 18),
                                )
                              else if (!widget.isLive && total > Duration.zero)
                                Text('${_fmt(pos)} / ${_fmt(total)}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                          if (!widget.isLive && total > Duration.zero) ...[
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: Colors.white24,
                              color: Colors.redAccent,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            widget.isLive
                                ? 'OK : pause  ·  ▲ ▼ : changer de chaîne  ·  Menu : langue et sous-titres'
                                : 'OK : pause  ·  ◀ ▶ : 10 s  ·  ▼ : langue et sous-titres',
                            style: const TextStyle(color: Colors.white54, fontSize: 13),
                          ),
                        ],
                      );
                    },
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

/// Langue audio et sous-titres, au choix avec la télécommande.
class _TracksDialog extends StatelessWidget {
  final Player player;
  final bool isLive;
  const _TracksDialog({required this.player, required this.isLive});

  String _name(String? title, String? lang, String id) {
    final parts = [title, lang?.toUpperCase()].where((x) => x != null && x.isNotEmpty).toList();
    return parts.isEmpty ? 'Piste $id' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tracks = player.state.tracks;
    final cur = player.state.track;
    final audio = tracks.audio.where((t) => t.id != 'auto' && t.id != 'no').toList();
    final subs = tracks.subtitle.where((t) => t.id != 'auto').toList();
    var first = true;
    Widget tile(String label, bool selected, VoidCallback onTap) {
      final af = first;
      first = false;
      return ListTile(
        autofocus: af,
        leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
        title: Text(label),
        onTap: onTap,
      );
    }

    return AlertDialog(
      title: const Text('Langue et sous-titres'),
      content: SizedBox(
        width: 480,
        child: ListView(
          shrinkWrap: true,
          children: [
            if (audio.length > 1) ...[
              const Padding(padding: EdgeInsets.all(8), child: Text('Audio', style: TextStyle(fontWeight: FontWeight.bold))),
              for (final a in audio)
                tile(_name(a.title, a.language, a.id), a == cur.audio, () {
                  player.setAudioTrack(a);
                  Navigator.pop(context);
                }),
            ],
            const Padding(padding: EdgeInsets.all(8), child: Text('Sous-titres', style: TextStyle(fontWeight: FontWeight.bold))),
            for (final s in subs)
              tile(s.id == 'no' ? 'Aucun' : _name(s.title, s.language, s.id), s == cur.subtitle, () {
                player.setSubtitleTrack(s);
                Navigator.pop(context);
              }),
            if (!isLive)
              ListTile(
                leading: const Icon(Icons.travel_explore),
                title: const Text('Chercher des sous-titres en ligne'),
                onTap: () {
                  final ctx = Navigator.of(context, rootNavigator: true).context;
                  Navigator.pop(context);
                  showOnlineSubtitleSearch(ctx);
                },
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
    );
  }
}
