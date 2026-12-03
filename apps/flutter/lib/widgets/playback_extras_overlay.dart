import 'dart:async';

import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/services/event_bus.dart';
import 'package:another_iptv_player/services/playback_extras_service.dart';
import 'package:another_iptv_player/services/player_state.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart' hide PlayerState;
import 'package:url_launcher/url_launcher.dart';

/// Bouton « Passer l'intro / le récap » et « Épisode suivant » pendant le
/// générique, posé au-dessus de la vidéo. Remet aussi le sous-titre en ligne
/// choisi la fois précédente.
class PlaybackExtrasOverlay extends StatefulWidget {
  final Player player;
  final ContentItem initial;
  final bool Function() hasNext;

  const PlaybackExtrasOverlay({
    super.key,
    required this.player,
    required this.initial,
    required this.hasNext,
  });

  @override
  State<PlaybackExtrasOverlay> createState() => _PlaybackExtrasOverlayState();
}

class _PlaybackExtrasOverlayState extends State<PlaybackExtrasOverlay> {
  late ContentItem _item = widget.initial;
  final List<StreamSubscription> _subs = [];
  List<SkipSegment> _segments = const [];
  SkipSegment? _current;
  final Set<SkipSegment> _dismissed = {};
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _subs.add(EventBus().on<ContentItem>('player_content_item').listen((item) {
      if (item.id == _item.id) return;
      _item = item;
      _segments = const [];
      _dismissed.clear();
      _setCurrent(null);
      _load();
    }));
    _subs.add(EventBus().on<SubtitleTrack>('external_subtitle').listen((track) {
      widget.player.setSubtitleTrack(track);
    }));
    _subs.add(widget.player.stream.position.listen(_onPosition));
    _load();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (_item.contentType == ContentType.liveStream) return;
    final token = ++_loadToken;
    final item = _item;
    final target = await PlaybackExtras.targetOf(item);
    if (target == null || token != _loadToken) return;

    // Sous-titre en ligne choisi la dernière fois pour ce titre.
    unawaited(_restoreSubtitle(item, target));

    // La durée sert à reconnaître la bonne version (cinéma, longue...).
    var duration = widget.player.state.duration;
    for (var i = 0; i < 20 && duration == Duration.zero; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (token != _loadToken) return;
      duration = widget.player.state.duration;
    }
    final segs = await PlaybackExtras.segments(target, duration);
    if (token != _loadToken || !mounted) return;
    _segments = segs;
    _onPosition(widget.player.state.position);
  }

  Future<void> _restoreSubtitle(ContentItem item, PlayingTarget target) async {
    try {
      final s = await PlaybackExtras.rememberedChoice(item);
      if (s == null) return;
      final text = await PlaybackExtras.download(s, episode: target.episode);
      if (text == null || item.id != _item.id) return;
      // Laisse le temps au lecteur d'ouvrir la vidéo.
      await Future.delayed(const Duration(seconds: 2));
      widget.player.setSubtitleTrack(SubtitleTrack.data(text, title: s.name, language: s.language));
    } catch (_) {}
  }

  void _onPosition(Duration pos) {
    if (_segments.isEmpty) return;
    final ms = pos.inMilliseconds;
    SkipSegment? found;
    for (final s in _segments) {
      if (ms >= s.startMs && ms < s.endMs - 1000 && !_dismissed.contains(s)) {
        found = s;
        break;
      }
    }
    // Générique d'un film : rien à proposer (pas d'épisode suivant).
    if (found?.kind == 'credits' && !(_item.contentType == ContentType.series && widget.hasNext())) {
      found = null;
    }
    _setCurrent(found);
  }

  void _setCurrent(SkipSegment? s) {
    if (s == _current || !mounted) return;
    setState(() => _current = s);
  }

  void _skip() {
    final s = _current;
    if (s == null) return;
    _dismissed.add(s);
    if (s.kind == 'credits') {
      widget.player.next();
    } else {
      widget.player.seek(Duration(milliseconds: s.endMs));
    }
    _setCurrent(null);
  }

  @override
  Widget build(BuildContext context) {
    final s = _current;
    return Positioned(
      right: 24,
      bottom: 96,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: s == null
            ? const SizedBox.shrink()
            : Row(
                key: ValueKey(s),
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    autofocus: true,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    ),
                    onPressed: _skip,
                    icon: Icon(s.kind == 'credits' ? Icons.skip_next : Icons.fast_forward),
                    label: Text(
                      s.kind == 'credits' ? 'Épisode suivant' : s.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Ignorer',
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () {
                      _dismissed.add(s);
                      _setCurrent(null);
                    },
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Recherche de sous-titres en ligne pour ce qui est en train de jouer.
Future<void> showOnlineSubtitleSearch(BuildContext context) async {
  final item = PlayerState.currentContent;
  if (item == null) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _SubtitleSearchDialog(item: item),
  );
}

class _SubtitleSearchDialog extends StatefulWidget {
  final ContentItem item;
  const _SubtitleSearchDialog({required this.item});

  @override
  State<_SubtitleSearchDialog> createState() => _SubtitleSearchDialogState();
}

class _SubtitleSearchDialogState extends State<_SubtitleSearchDialog> {
  bool _hasKey = false;
  bool _loading = true;
  String? _error;
  String _lang = 'FR';
  PlayingTarget? _target;
  List<OnlineSubtitle> _results = const [];
  String? _applying;
  final _keyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _hasKey = await PlaybackExtras.subdlKey() != null;
    if (_hasKey) {
      await _search();
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _target ??= await PlaybackExtras.targetOf(widget.item);
      if (_target == null) {
        _error = 'Film ou épisode introuvable sur TMDB (clé TMDB nécessaire).';
      } else {
        _results = await PlaybackExtras.searchSubtitles(_target!, languages: _lang);
        if (_results.isEmpty) _error = 'Aucun sous-titre trouvé dans cette langue.';
      }
    } catch (_) {
      _error = 'SubDL ne répond pas. Réessaie dans un instant.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveKey() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await PlaybackExtras.testSubdlKey(key);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _loading = false;
        _error = err;
      });
      return;
    }
    await PlaybackExtras.setSubdlKey(key);
    _hasKey = true;
    await _search();
  }

  Future<void> _apply(OnlineSubtitle s) async {
    setState(() => _applying = s.url);
    try {
      final text = await PlaybackExtras.download(s, episode: _target?.episode);
      if (text == null) throw StateError('empty');
      EventBus().emit('external_subtitle', SubtitleTrack.data(text, title: s.name, language: s.language));
      await PlaybackExtras.rememberChoice(widget.item, s);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _applying = null;
          _error = 'Téléchargement impossible, essaie un autre fichier.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sous-titres en ligne'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: _hasKey ? _buildResults() : _buildKeyForm(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }

  Widget _buildKeyForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Les sous-titres viennent de SubDL. Il faut une clé gratuite :\n'
          '1. Crée un compte sur subdl.com\n'
          '2. Ouvre la page « API » de ton compte et copie la clé\n'
          '3. Colle-la ci-dessous.',
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => launchUrl(Uri.parse('https://subdl.com/panel/api'), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Ouvrir subdl.com'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _keyCtrl,
          decoration: const InputDecoration(labelText: 'Clé API SubDL', border: OutlineInputBorder()),
          onSubmitted: (_) => _saveKey(),
        ),
        const SizedBox(height: 12),
        if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
        const Spacer(),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _loading ? null : _saveKey,
            child: _loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Enregistrer et chercher'),
          ),
        ),
      ],
    );
  }

  Widget _buildResults() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final l in const [('FR', 'Français'), ('EN', 'Anglais'), ('AR', 'Arabe'), ('ES', 'Espagnol')])
              ChoiceChip(
                label: Text(l.$2),
                selected: _lang == l.$1,
                onSelected: (_) {
                  if (_lang == l.$1) return;
                  _lang = l.$1;
                  _search();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (_, i) {
                    final s = _results[i];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.subtitles_outlined),
                      title: Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(s.language),
                      trailing: _applying == s.url
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : null,
                      onTap: _applying == null ? () => _apply(s) : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
