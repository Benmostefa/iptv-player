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

  Widget _round(IconData icon, VoidCallback onTap, {double size = 56, String? tip}) {
    return Tooltip(
      message: tip ?? '',
      child: Material(
        color: const Color(0xFF1F2530),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: size, height: size, child: Icon(icon, color: Colors.white, size: size * 0.45)),
        ),
      ),
    );
  }

  Widget _buildRemote() {
    const k = RemoteControlClient.key;
    const p = RemoteControlClient.player;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _round(Icons.arrow_back, () => k('back'), tip: 'Retour'),
            _round(Icons.home_outlined, () => k('home'), tip: 'Accueil'),
            _round(Icons.more_horiz, () => k('menu'), tip: 'Menu'),
          ],
        ),
        const SizedBox(height: 24),
        // Croix directionnelle avec OK au centre.
        Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: const BoxDecoration(color: Color(0xFF1A1F28), shape: BoxShape.circle),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(top: 8, child: _pad(Icons.keyboard_arrow_up, () => k('up'))),
                Positioned(bottom: 8, child: _pad(Icons.keyboard_arrow_down, () => k('down'))),
                Positioned(left: 8, child: _pad(Icons.keyboard_arrow_left, () => k('left'))),
                Positioned(right: 8, child: _pad(Icons.keyboard_arrow_right, () => k('right'))),
                Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => k('ok'),
                    child: const SizedBox(
                      width: 96,
                      height: 96,
                      child: Center(
                        child: Text('OK', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _round(Icons.skip_previous, () => p('previous'), size: 48, tip: 'Précédent'),
            _round(Icons.replay_10, () => p('rewind'), size: 52, tip: 'Reculer 10 s'),
            _round(Icons.play_arrow, () => p('playpause'), size: 64, tip: 'Lecture / pause'),
            _round(Icons.forward_30, () => p('forward'), size: 52, tip: 'Avancer 30 s'),
            _round(Icons.skip_next, () => p('next'), size: 48, tip: 'Suivant'),
          ],
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton.icon(
            onPressed: () => p('tracks'),
            icon: const Icon(Icons.subtitles_outlined),
            label: const Text('Langue et sous-titres'),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Taper du texte (recherche sur la télé)',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0xFF1F2530),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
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
        const SizedBox(height: 8),
        const Text(
          'Sélectionne d\'abord le champ de recherche sur la télé, puis tape ici.',
          style: TextStyle(color: Colors.white38, fontSize: 12),
        ),
      ],
    );
  }

  Widget _pad(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 72, height: 72, child: Icon(icon, color: Colors.white, size: 44)),
      ),
    );
  }
}
