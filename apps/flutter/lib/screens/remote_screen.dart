import 'dart:async';
import 'package:another_iptv_player/services/remote_control.dart';
import 'package:flutter/material.dart';

/// Le téléphone devient la télécommande de la télé (ou du PC) sur le Wi-Fi.
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  List<RemoteDevice> _devices = const [];
  bool _searching = false;
  String? _error;
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    RemoteControlClient.remindMsg.addListener(_onRemind);
    _start();
  }

  @override
  void dispose() {
    RemoteControlClient.remindMsg.removeListener(_onRemind);
    _flashTimer?.cancel();
    super.dispose();
  }

  void _onRemind() {
    final msg = RemoteControlClient.remindMsg.value;
    if (msg == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));
  }

  Future<void> _start() async {
    if (RemoteControlClient.connected.value != null) return;
    final last = await RemoteControlClient.last();
    if (last != null) {
      final err = await RemoteControlClient.connect(last.$1, last.$2);
      if (err == null) return;
    }
    await _search();
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _error = null;
    });
    final list = await RemoteControlClient.discover();
    if (!mounted) return;
    setState(() {
      _devices = list;
      _searching = false;
    });
  }

  Future<void> _pair(RemoteDevice d) async {
    final code = await _ask('Code de « ${d.name} »', 'Le code à 4 chiffres est sur la télé : Réglages → Télécommande.', number: true);
    if (code == null || code.isEmpty) return;
    setState(() => _error = null);
    final err = await RemoteControlClient.connect(d, code.trim());
    if (mounted && err != null) setState(() => _error = err);
  }

  Future<void> _manual() async {
    final ip = await _ask('Adresse de la télé', 'Exemple : 192.168.1.25 (affichée sur la télé : Réglages → Télécommande).');
    if (ip == null || ip.trim().isEmpty) return;
    await _pair(RemoteDevice(ip.trim(), ip.trim(), 8642));
  }

  Future<String?> _ask(String title, String hint, {bool number = false}) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(hint),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: number ? TextInputType.number : TextInputType.url,
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RemoteDevice?>(
      valueListenable: RemoteControlClient.connected,
      builder: (context, device, _) => Scaffold(
        backgroundColor: const Color(0xFF101318),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          title: Text(device == null ? 'Télécommande' : device.name),
          actions: [
            if (device != null)
              IconButton(
                tooltip: 'Changer d\'appareil',
                onPressed: () async {
                  await RemoteControlClient.disconnect();
                  _search();
                },
                icon: const Icon(Icons.link_off),
              ),
          ],
        ),
        body: SafeArea(child: device == null ? _buildChooser() : _buildRemote()),
      ),
    );
  }

  Widget _buildChooser() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          "Ouvre l'application sur la télé (ou le PC), sur le même Wi-Fi que ce téléphone.",
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 16),
        if (_searching) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        for (final d in _devices)
          Card(
            child: ListTile(
              leading: const Icon(Icons.tv),
              title: Text(d.name),
              subtitle: Text(d.host),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _pair(d),
            ),
          ),
        if (!_searching && _devices.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Aucun appareil trouvé automatiquement.', style: TextStyle(color: Colors.white54)),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _searching ? null : _search, icon: const Icon(Icons.refresh), label: const Text('Chercher à nouveau')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _manual, icon: const Icon(Icons.edit), label: const Text("Saisir l'adresse à la main")),
      ],
    );
  }

  static const _purple = Color(0xFF7B5CFF);
  static const _panel = Color(0xFF1E222B);
  int _tab = 0;

  // ---- Retour visuel sur le téléphone ----------------------------------------
  (IconData, String, double?)? _flashInfo;
  Timer? _flashTimer;

  void _flash(IconData icon, String text, [double? value]) {
    _flashTimer?.cancel();
    setState(() => _flashInfo = (icon, text, value));
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _flashInfo = null);
    });
  }

  String _clock(int s) {
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = (s % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
  }

  void _seekFlash(Map<String, dynamic> st, int delta) {
    final dur = (st['dur'] as num?)?.toInt() ?? 0;
    final pos = (((st['pos'] as num?)?.toInt() ?? 0) + delta).clamp(0, dur > 0 ? dur : 1 << 30);
    RemoteControlClient.state.value = {...RemoteControlClient.state.value, 'pos': pos};
    _flash(delta > 0 ? Icons.forward_30 : Icons.replay_10,
        dur > 0 ? '${_clock(pos)} / ${_clock(dur)}' : (delta > 0 ? '+$delta s' : '$delta s'), dur > 0 ? pos / dur : null);
  }

  Widget _flashCard() {
    final f = _flashInfo!;
    return Container(
      width: 220,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _purple.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(f.$1, color: Colors.white, size: 46),
          const SizedBox(height: 10),
          Text(f.$2, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
          if (f.$3 != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: f.$3!.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(_purple),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Grand bouton d'une ligne (icône + texte), deux par rangée.
  Widget _wide(IconData icon, String label, VoidCallback onTap, {bool active = false}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: active ? Colors.amber.withValues(alpha: 0.25) : _panel,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: SizedBox(
                height: 46,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: active ? Colors.amber : Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _btn(IconData icon, VoidCallback onTap, {String? tip, double size = 52, Color? color, Color iconColor = Colors.white}) {
    return Tooltip(
      message: tip ?? '',
      child: Material(
        color: color ?? _panel,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(width: size, height: size, child: Icon(icon, color: iconColor, size: size * 0.46)),
        ),
      ),
    );
  }

  /// Bloc vertical « + / VOL / − » ou « ˄ / CH / ˅ ».
  Widget _rocker(String label, IconData up, IconData down, VoidCallback onUp, VoidCallback onDown, double h) {
    return Container(
      width: 64,
      height: h,
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(32)),
      child: Column(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              onTap: onUp,
              child: Center(child: Icon(up, color: _purple, size: 30)),
            ),
          ),
          Text(label, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
              onTap: onDown,
              child: Center(child: Icon(down, color: _purple, size: 30)),
            ),
          ),
        ],
      ),
    );
  }

  /// Croix violette avec OK au centre.
  Widget _cross(double size) {
    final arm = size * 0.36;
    Widget arrow(IconData icon, String k, Alignment a) => Align(
          alignment: a,
          child: SizedBox(
            width: arm,
            height: arm,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => RemoteControlClient.key(k),
              child: Icon(icon, color: Colors.white, size: arm * 0.5),
            ),
          ),
        );
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Center(
            child: Container(
              width: arm,
              height: size,
              decoration: BoxDecoration(color: _purple, borderRadius: BorderRadius.circular(arm / 2)),
            ),
          ),
          Center(
            child: Container(
              width: size,
              height: arm,
              decoration: BoxDecoration(color: _purple, borderRadius: BorderRadius.circular(arm / 2)),
            ),
          ),
          arrow(Icons.keyboard_arrow_up, 'up', Alignment.topCenter),
          arrow(Icons.keyboard_arrow_down, 'down', Alignment.bottomCenter),
          arrow(Icons.keyboard_arrow_left, 'left', Alignment.centerLeft),
          arrow(Icons.keyboard_arrow_right, 'right', Alignment.centerRight),
          Center(
            child: Material(
              color: const Color(0xFF6448E8),
              shape: const CircleBorder(side: BorderSide(color: Colors.white54, width: 1.5)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => RemoteControlClient.key('ok'),
                child: SizedBox(
                  width: arm * 1.05,
                  height: arm * 1.05,
                  child: const Center(
                    child: Text('OK', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRemote() {
    return Column(
      children: [
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [_remotePad(), _channels(), _matchesTab(), _guideTab(), _keyboard()],
          ),
        ),
        NavigationBar(
          backgroundColor: const Color(0xFF15181F),
          indicatorColor: _purple.withValues(alpha: 0.35),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() => _tab = i);
            if (i == 1) RemoteControlClient.requestFavorites();
            if (i == 2) RemoteControlClient.requestMatches();
            if (i == 3) RemoteControlClient.requestGuide();
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.settings_remote), label: 'Télécommande'),
            NavigationDestination(icon: Icon(Icons.star), label: 'Favoris'),
            NavigationDestination(icon: Icon(Icons.sports_soccer), label: 'Matchs'),
            NavigationDestination(icon: Icon(Icons.event_note), label: 'Programme'),
            NavigationDestination(icon: Icon(Icons.keyboard), label: 'Clavier'),
          ],
        ),
      ],
    );
  }

  /// Bouton avec une petite légende dessous (pour savoir à quoi il sert).
  Widget _labeled(Widget button, String label) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button,
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        ],
      );

  /// Raccourcis vers les pages de l'appli sur la télé / le PC.
  Widget _shortcut(IconData icon, String label, int tab) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: _panel,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => tab < 0 ? RemoteControlClient.coverFlow() : RemoteControlClient.tab(tab),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Icon(icon, color: Colors.white, size: 22),
                    const SizedBox(height: 4),
                    Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _remotePad() {
    const k = RemoteControlClient.key;
    const p = RemoteControlClient.player;
    return ValueListenableBuilder<Map<String, dynamic>>(
      valueListenable: RemoteControlClient.state,
      builder: (context, st, _) {
        final playing = st['playing'] == true;
        final muted = st['muted'] == true;
        final vol = (st['volume'] as num?)?.toInt() ?? 100;
        final live = st['live'] == true;
        final fav = st['fav'] == true;
        final canFav = st['canFav'] == true;
        final title = '${st['title'] ?? ''}';
        // Mise à jour immédiate de l'icône (la télé confirme juste après).
        void optimistic(Map<String, dynamic> change) =>
            RemoteControlClient.state.value = {...RemoteControlClient.state.value, ...change};
        final reminder = st['reminder'] is Map ? Map<String, dynamic>.from(st['reminder'] as Map) : null;
        return LayoutBuilder(builder: (context, c) {
          final cross = (c.maxWidth - 2 * 64 - 48).clamp(180.0, 280.0);
          return Stack(children: [
            ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                decoration: BoxDecoration(color: const Color(0xFF1B5E20), borderRadius: BorderRadius.circular(24)),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title.isNotEmpty
                            ? '${RemoteControlClient.connected.value?.name ?? ''} · $title'
                            : 'Connecté à ${RemoteControlClient.connected.value?.name ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              if (reminder != null) ...[
                const SizedBox(height: 10),
                Material(
                  color: const Color(0xFF2E3B14),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: RemoteControlClient.remindPlay,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_active, color: Color(0xFFB9F35A)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${reminder['title']} · ${_hm(reminder['time'] as String?)}'
                              '${'${reminder['channel']}'.isNotEmpty ? '\n${reminder['channel']}' : ''}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const Text('LANCER', style: TextStyle(color: Color(0xFFB9F35A), fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              // Raccourcis : Films, Séries, TV, Favoris.
              Row(
                children: [
                  _shortcut(Icons.movie_outlined, 'Films', 2),
                  _shortcut(Icons.tv_outlined, 'Séries', 3),
                  _shortcut(Icons.live_tv, 'TV', 1),
                  _shortcut(Icons.favorite_border, 'Favoris', 0),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  // Mode enfants : affiches -10 ans et horreur floutées.
                  _wide(
                    st['kids'] == true ? Icons.visibility_off : Icons.visibility,
                    st['kids'] == true ? 'Affiches floutées' : 'Flouter',
                    () {
                      RemoteControlClient.kids();
                      _flash(st['kids'] == true ? Icons.visibility : Icons.visibility_off,
                          st['kids'] == true ? 'Affiches visibles' : 'Affiches floutées');
                    },
                    active: st['kids'] == true,
                  ),
                  _wide(Icons.view_carousel_outlined, 'Cover Flow', RemoteControlClient.coverFlow),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _labeled(_btn(Icons.arrow_back, () => k('back'), tip: 'Retour', size: 60, color: _purple), 'Retour'),
                  _labeled(_btn(Icons.home_outlined, () => k('home'), tip: 'Accueil', size: 60, color: _purple), 'Accueil'),
                  _labeled(_btn(Icons.more_horiz, () => k('menu'), tip: 'Menu', size: 60, color: _purple), 'Menu'),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _rocker('VOL', Icons.add, Icons.remove, () {
                    final v = (vol + 10).clamp(0, 100);
                    optimistic({'volume': v, 'muted': false});
                    _flash(Icons.volume_up, 'Volume $v', v / 100);
                    p('vol+');
                  }, () {
                    final v = (vol - 10).clamp(0, 100);
                    optimistic({'volume': v, 'muted': v == 0});
                    _flash(v == 0 ? Icons.volume_off : Icons.volume_down, v == 0 ? 'Muet' : 'Volume $v', v / 100);
                    p('vol-');
                  }, cross),
                  _cross(cross),
                  _rocker('CH', Icons.keyboard_arrow_up, Icons.keyboard_arrow_down, () => p('ch+'), () => p('ch-'), cross),
                ],
              ),
              const SizedBox(height: 12),
              // Niveau du volume de la télé / du PC.
              Row(
                children: [
                  Icon(muted ? Icons.volume_off : Icons.volume_up, color: muted ? Colors.redAccent : Colors.white70, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: muted ? 0 : vol / 100,
                        minHeight: 8,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation(_purple),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 44,
                    child: Text(muted ? 'Muet' : '$vol',
                        textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _labeled(
                    _btn(muted ? Icons.volume_off : Icons.volume_up, () {
                      optimistic({'muted': !muted, 'volume': muted ? 100 : 0});
                      _flash(muted ? Icons.volume_up : Icons.volume_off, muted ? 'Son remis' : 'Muet', muted ? 1.0 : 0.0);
                      p('mute');
                    }, tip: muted ? 'Remettre le son' : 'Couper le son', iconColor: muted ? Colors.redAccent : Colors.white),
                    muted ? 'Son' : 'Muet',
                  ),
                  if (!live) _labeled(_btn(Icons.replay_10, () {
                        _seekFlash(st, -10);
                        p('rewind');
                      }, tip: 'Reculer 10 s'), '−10 s'),
                  _labeled(
                    _btn(playing ? Icons.pause : Icons.play_arrow, () {
                      optimistic({'playing': !playing});
                      _flash(playing ? Icons.pause : Icons.play_arrow, playing ? 'Pause' : 'Lecture');
                      p('playpause');
                    }, tip: playing ? 'Pause' : 'Lecture', size: 64, color: _purple),
                    playing ? 'Pause' : 'Lecture',
                  ),
                  if (!live) _labeled(_btn(Icons.forward_30, () {
                        _seekFlash(st, 30);
                        p('forward');
                      }, tip: 'Avancer 30 s'), '+30 s'),
                  if (canFav || live)
                    _labeled(
                      _btn(fav ? Icons.star : Icons.star_border, () {
                        optimistic({'fav': !fav});
                        _flash(fav ? Icons.star_border : Icons.star, fav ? 'Retirée des favoris' : 'Ajoutée aux favoris');
                        p('fav');
                      }, tip: 'Chaîne en favori', iconColor: fav ? Colors.amber : Colors.white),
                      'Favori',
                    ),
                ],
              ),
            ],
            ),
            // Retour sur le téléphone : on voit le volume, la pause, etc.
            // sans regarder la télé.
            if (_flashInfo != null) Positioned.fill(child: IgnorePointer(child: Center(child: _flashCard()))),
          ]);
        });
      },
    );
  }

  String _hm(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '--:--';
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _netImage(String url, double size, IconData fallback) {
    if (url.isEmpty) return Icon(fallback, color: Colors.white38, size: size * 0.7);
    return Image.network(url, width: size, height: size, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(fallback, color: Colors.white38, size: size * 0.7));
  }

  void _launch(String id, String name) {
    RemoteControlClient.live(id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('« $name » sur la télé'), duration: const Duration(seconds: 2)),
    );
  }

  /// Matchs : aujourd'hui (en direct, à venir, terminés) puis la semaine.
  Widget _matchesTab() {
    return ValueListenableBuilder<List<Map<String, dynamic>>?>(
      valueListenable: RemoteControlClient.matches,
      builder: (context, list, _) {
        if (list == null) {
          return const Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Recherche des matchs et des chaînes…', style: TextStyle(color: Colors.white60)),
            ]),
          );
        }
        if (list.isEmpty) {
          return const Center(child: Text('Aucun match trouvé.', style: TextStyle(color: Colors.white60)));
        }
        // Filtre par sport (Foot, Basket, Combat…).
        final sports = <String>{for (final m in list) '${m['sport'] ?? ''}'}..remove('');
        final shown = _sport == 'Tous' ? list : list.where((m) => m['sport'] == _sport).toList();
        final now = DateTime.now();
        final sections = <(String, List<Map<String, dynamic>>)>[
          ('Aujourd\'hui · ${_dateLabel(now)}', const []),
          ('En direct', shown.where((m) => m['today'] == true && m['live'] == true).toList()),
          ('Prochainement', shown.where((m) => m['today'] == true && m['live'] != true && m['finished'] != true).toList()),
          ('Terminés', shown.where((m) => m['today'] == true && m['finished'] == true).toList()),
        ];
        final days = <String, List<Map<String, dynamic>>>{};
        for (final m in shown.where((m) => m['today'] != true)) {
          final d = DateTime.tryParse('${m['time']}')?.toLocal();
          if (d == null) continue;
          final tomorrow = DateTime(now.year, now.month, now.day + 1);
          final label = (d.year == tomorrow.year && d.month == tomorrow.month && d.day == tomorrow.day)
              ? 'Demain · ${_dateLabel(d)}'
              : _dateLabel(d, capital: true);
          days.putIfAbsent(label, () => []).add(m);
        }
        for (final e in days.entries) {
          sections.add((e.key, const []));
          sections.add(('', e.value));
        }
        return RefreshIndicator(
          onRefresh: () async => RemoteControlClient.requestMatches(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final sp in ['Tous', ...sports])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_sportName(sp)),
                          selected: _sport == sp,
                          showCheckmark: false,
                          selectedColor: const Color(0xFFB9F35A),
                          labelStyle: TextStyle(color: _sport == sp ? Colors.black : Colors.white),
                          backgroundColor: _panel,
                          side: BorderSide.none,
                          onSelected: (_) => setState(() => _sport = sp),
                        ),
                      ),
                  ],
                ),
              ),
              for (final (name, items) in sections)
                if (items.isEmpty && name.isNotEmpty && !const ['En direct', 'Prochainement', 'Terminés'].contains(name))
                  // Titre du jour (avec la date).
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 18, 4, 4),
                    child: Text(name,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  )
                else if (items.isNotEmpty) ...[
                  if (name.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                      child: Text(name.toUpperCase(),
                          style: TextStyle(
                              color: name == 'En direct'
                                  ? Colors.redAccent
                                  : (name == 'Terminés' ? Colors.white54 : const Color(0xFFB9F35A)),
                              fontSize: 13,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w800)),
                    ),
                  for (final m in items) _matchRow(m),
                ],
            ],
          ),
        );
      },
    );
  }

  String _sport = 'Tous';

  static const _jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  static const _mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre',
      'octobre', 'novembre', 'décembre'];

  String _dateLabel(DateTime d, {bool capital = false}) {
    final j = _jours[d.weekday - 1];
    return '${capital ? j[0].toUpperCase() + j.substring(1) : j} ${d.day} ${_mois[d.month - 1]}';
  }

  String _sportName(String s) => switch (s) {
        'Tous' => 'Tous',
        'Soccer' => '⚽ Foot',
        'Basketball' => '🏀 Basket',
        'Fighting' => '🥊 Combat',
        'Tennis' => '🎾 Tennis',
        'Motorsport' => '🏎️ Auto / moto',
        'Rugby' => '🏉 Rugby',
        'American Football' => '🏈 Foot US',
        'Ice Hockey' => '🏒 Hockey',
        'Handball' => '🤾 Handball',
        _ => s,
      };

  String _matchKey(Map<String, dynamic> m) {
    final t = DateTime.tryParse('${m['time']}');
    return '${m['home']}|${m['away']}|${t?.toUtc().toIso8601String()}';
  }

  Widget _matchRow(Map<String, dynamic> m) {
    final live = m['live'] == true;
    final done = m['finished'] == true;
    final today = m['today'] == true;
    final channels = [for (final c in (m['channels'] as List? ?? const [])) if (c is Map) Map<String, dynamic>.from(c)];
    final score = (live || done) ? '${m['homeScore'] ?? 0} - ${m['awayScore'] ?? 0}' : '0 - 0';
    final d = DateTime.tryParse('${m['time']}')?.toLocal();
    const days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
    final when = !today && d != null ? '${days[d.weekday - 1]} ${_hm(m['time'] as String?)}' : _hm(m['time'] as String?);
    Widget team(String name, String badge, TextAlign align) => Expanded(
          child: Column(children: [
            _netImage(badge.isEmpty ? '' : '$badge/tiny', 34, Icons.shield_outlined),
            const SizedBox(height: 4),
            Text(name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ]),
        );
    return Card(
      color: _panel,
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _matchChannels(m, channels),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text('${m['league'] ?? ''}',
                        overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
                  if ((RemoteControlClient.state.value['booked'] as List? ?? const []).contains(_matchKey(m))) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.notifications_active, color: Color(0xFFB9F35A), size: 15),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  team('${m['home']}', '${m['homeBadge'] ?? ''}', TextAlign.center),
                  Column(children: [
                    Text(score,
                        style: TextStyle(
                            color: live ? Colors.redAccent : Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      live ? 'EN DIRECT' : (done ? 'Terminé' : '$when → ${_hm(m['end'] as String?)}'),
                      style: TextStyle(color: live ? Colors.redAccent : Colors.white54, fontSize: 11),
                    ),
                  ]),
                  team('${m['away']}', '${m['awayBadge'] ?? ''}', TextAlign.center),
                ],
              ),
              if (channels.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.live_tv, color: _purple, size: 16),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${channels.first['name']}${channels.length > 1 ? '  +${channels.length - 1}' : ''}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _matchChannels(Map<String, dynamic> m, List<Map<String, dynamic>> channels) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF15181F),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(12),
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('${m['home']} – ${m['away']}',
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            if (m['live'] != true && m['finished'] != true)
              ValueListenableBuilder<Map<String, dynamic>>(
                valueListenable: RemoteControlClient.state,
                builder: (_, st, __) {
                  final key = _matchKey(m);
                  final booked = (st['booked'] as List? ?? const []).contains(key);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: booked ? Colors.white12 : const Color(0xFFB9F35A),
                        foregroundColor: booked ? Colors.white : Colors.black,
                      ),
                      onPressed: () => booked ? RemoteControlClient.unremind(key) : RemoteControlClient.remind(m),
                      icon: Icon(booked ? Icons.notifications_off : Icons.notifications_active),
                      label: Text(booked
                          ? 'Annuler la réservation'
                          : 'Réserver pour ${_hm(m['time'] as String?)} (rappel sur la télé)'),
                    ),
                  );
                },
              ),
            if (channels.isEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Aucune chaîne trouvée dans le programme (il n\'est connu que le jour du match).',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            for (final c in channels)
              ListTile(
                leading: SizedBox(width: 44, child: _netImage('${c['logo'] ?? ''}', 40, Icons.live_tv)),
                title: Text('${c['name']}', style: const TextStyle(color: Colors.white)),
                trailing: const Icon(Icons.play_circle, color: _purple),
                onTap: () {
                  Navigator.pop(ctx);
                  _launch('${c['id']}', '${c['name']}');
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Programme des chaînes favorites : en cours et à suivre.
  Widget _guideTab() {
    return ValueListenableBuilder<List<Map<String, dynamic>>?>(
      valueListenable: RemoteControlClient.guide,
      builder: (context, list, _) {
        if (list == null) return const Center(child: CircularProgressIndicator());
        if (list.isEmpty) {
          final err = RemoteControlClient.guideError.value;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                err != null
                    ? 'Programme indisponible : $err'
                    : 'Aucune chaîne favorite trouvée sur la télé / le PC.\n'
                        'Mets des chaînes en favori (bouton ★) pour voir ici ce qui passe dessus.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => RemoteControlClient.requestGuide(),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
            itemBuilder: (context, i) {
              final c = list[i];
              final now = c['now'] as Map?;
              final next = c['next'] as Map?;
              double progress = 0;
              final s = DateTime.tryParse('${now?['start']}');
              final e = DateTime.tryParse('${now?['end']}');
              if (s != null && e != null && e.isAfter(s)) {
                progress = (DateTime.now().difference(s).inSeconds / e.difference(s).inSeconds).clamp(0.0, 1.0);
              }
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                leading: SizedBox(width: 52, child: _netImage('${c['logo'] ?? ''}', 46, Icons.live_tv)),
                title: Text('${c['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (now != null) ...[
                      Text('${_hm(now['start'] as String?)}  ${now['title']}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation(_purple),
                      ),
                    ] else
                      const Text('Pas de programme', style: TextStyle(color: Colors.white38)),
                    if (next != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Ensuite ${_hm(next['start'] as String?)}  ${next['title']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white38, fontSize: 12)),
                      ),
                  ],
                ),
                trailing: const Icon(Icons.play_circle, color: _purple),
                onTap: () => _launch('${c['id']}', '${c['name']}'),
              );
            },
          ),
        );
      },
    );
  }

  Widget _channels() {
    return ValueListenableBuilder<List<RemoteFavorite>?>(
      valueListenable: RemoteControlClient.favorites,
      builder: (context, favs, _) {
        if (favs == null) return const Center(child: CircularProgressIndicator());
        if (favs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Aucune chaîne favorite.\nAjoute des chaînes en favori (bouton ★) pour les lancer d\'ici.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60),
              ),
            ),
          );
        }
        final live = favs;
        // Tuiles façon « Channels » : logo en grand sur un fond lumineux.
        const glows = [
          [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
          [Color(0xFFE53935), Color(0xFF8E0E00)],
          [Color(0xFF00B09B), Color(0xFF096B5B)],
          [Color(0xFF2F80ED), Color(0xFF0B3B8C)],
          [Color(0xFFF2994A), Color(0xFF9A3A0A)],
          [Color(0xFFEC008C), Color(0xFF6A0047)],
        ];
        Widget tile(RemoteFavorite f) {
          final g = glows[f.name.hashCode.abs() % glows.length];
          return GestureDetector(
            onTap: () {
              RemoteControlClient.play(f);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('« ${f.name} » sur la télé'), duration: const Duration(seconds: 2)),
              );
            },
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
                      boxShadow: [BoxShadow(color: g.first.withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 4))],
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Center(
                      child: f.image.isEmpty
                          ? Text(
                              f.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                            )
                          : Image.network(
                              f.image,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(Icons.live_tv, color: Colors.white70, size: 40),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          );
        }
        SliverGrid grid(List<RemoteFavorite> list) => SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 125,
                childAspectRatio: 0.82,
                mainAxisSpacing: 16,
                crossAxisSpacing: 14,
              ),
              delegate: SliverChildBuilderDelegate((_, i) => tile(list[i]), childCount: list.length),
            );
        Widget title(String t) => SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            );
        return RefreshIndicator(
          onRefresh: () async => RemoteControlClient.requestFavorites(),
          child: CustomScrollView(
            slivers: [
              if (live.isNotEmpty) ...[
                title('Chaînes favorites'),
                SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 12), sliver: grid(live)),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  Widget _keyboard() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Sélectionne le champ de recherche sur la télé, puis tape ici : le texte s\'écrit directement sur la télé.',
          style: TextStyle(color: Colors.white60),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          autofocus: false,
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: InputDecoration(
            hintText: 'Rechercher un film, une série, une chaîne…',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: _panel,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear, color: Colors.white54),
              onPressed: () {
                _text.clear();
                RemoteControlClient.text('clear');
              },
            ),
          ),
          textInputAction: TextInputAction.search,
          onChanged: (v) => RemoteControlClient.text('set', v),
          onSubmitted: (_) => RemoteControlClient.text('submit'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _purple, minimumSize: const Size.fromHeight(52)),
          onPressed: () => RemoteControlClient.text('submit'),
          icon: const Icon(Icons.search),
          label: const Text('Lancer la recherche'),
        ),
      ],
    );
  }
}
