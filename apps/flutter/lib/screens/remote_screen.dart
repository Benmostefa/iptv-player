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
    _start();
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
            children: [_remotePad(), _channels(), _keyboard()],
          ),
        ),
        NavigationBar(
          backgroundColor: const Color(0xFF15181F),
          indicatorColor: _purple.withValues(alpha: 0.35),
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() => _tab = i);
            if (i == 1) RemoteControlClient.requestFavorites();
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.settings_remote), label: 'Télécommande'),
            NavigationDestination(icon: Icon(Icons.live_tv), label: 'Favoris'),
            NavigationDestination(icon: Icon(Icons.keyboard), label: 'Clavier'),
          ],
        ),
      ],
    );
  }

  Widget _remotePad() {
    const k = RemoteControlClient.key;
    const p = RemoteControlClient.player;
    return LayoutBuilder(builder: (context, c) {
      final cross = (c.maxWidth - 2 * 64 - 48).clamp(180.0, 280.0);
      return ListView(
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
                    'Connecté à ${RemoteControlClient.connected.value?.name ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _btn(Icons.arrow_back, () => k('back'), tip: 'Retour', size: 60, color: _purple),
              _btn(Icons.home_outlined, () => k('home'), tip: 'Accueil', size: 60, color: _purple),
              _btn(Icons.more_horiz, () => k('menu'), tip: 'Menu', size: 60, color: _purple),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _rocker('VOL', Icons.add, Icons.remove, () => p('vol+'), () => p('vol-'), cross),
              _cross(cross),
              _rocker('CH', Icons.keyboard_arrow_up, Icons.keyboard_arrow_down, () => p('ch+'), () => p('ch-'), cross),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _btn(Icons.volume_off, () => p('mute'), tip: 'Couper le son'),
              _btn(Icons.replay_10, () => p('rewind'), tip: 'Reculer 10 s'),
              _btn(Icons.play_arrow, () => p('playpause'), tip: 'Lecture / pause', size: 64, color: _purple),
              _btn(Icons.forward_30, () => p('forward'), tip: 'Avancer 30 s'),
              _btn(Icons.subtitles_outlined, () => p('tracks'), tip: 'Langue et sous-titres'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton.icon(
                onPressed: () => p('previous'),
                icon: const Icon(Icons.skip_previous, color: Colors.white70),
                label: const Text('Précédent', style: TextStyle(color: Colors.white70)),
              ),
              TextButton.icon(
                onPressed: () => p('next'),
                icon: const Icon(Icons.skip_next, color: Colors.white70),
                label: const Text('Suivant', style: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ],
      );
    });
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
                'Aucun favori sur la télé.\nAjoute des chaînes en favori (cœur) pour les lancer d\'ici.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60),
              ),
            ),
          );
        }
        final live = favs.where((f) => f.type == 'liveStream').toList();
        final other = favs.where((f) => f.type != 'liveStream').toList();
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
                title('Chaînes'),
                SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 12), sliver: grid(live)),
              ],
              if (other.isNotEmpty) ...[
                title('Films et séries favoris'),
                SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 12), sliver: grid(other)),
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
