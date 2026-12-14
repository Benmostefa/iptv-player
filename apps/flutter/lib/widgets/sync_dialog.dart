import 'package:another_iptv_player/services/remote_control.dart';
import 'package:another_iptv_player/services/sync_service.dart';
import 'package:flutter/material.dart';

/// Fenêtre « Synchroniser les favoris ».
/// PC / télé : affiche le code à taper sur le téléphone.
/// Téléphone : cherche le PC / la télé sur le Wi-Fi et synchronise.
Future<void> showSyncDialog(BuildContext context) {
  return showDialog(context: context, builder: (_) => const _SyncDialog());
}

String _ago(DateTime? d) {
  if (d == null) return 'jamais';
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 1) return 'à l\'instant';
  if (m < 60) return 'il y a $m min';
  final h = m ~/ 60;
  if (h < 24) return 'il y a $h h';
  return 'le ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}

class _SyncDialog extends StatefulWidget {
  const _SyncDialog();

  @override
  State<_SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends State<_SyncDialog> {
  List<RemoteDevice>? _devices;
  RemoteDevice? _picked;
  final _code = TextEditingController();
  String? _result;
  bool _busy = false;
  (RemoteDevice, String)? _saved;

  @override
  void initState() {
    super.initState();
    if (!RemoteControlServer.running) _search();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _devices = null;
      _result = null;
    });
    _saved = await SyncService.savedDevice();
    final found = await RemoteControlClient.discover();
    final mine = await RemoteControlServer.localIp();
    if (!mounted) return;
    setState(() {
      _devices = [for (final d in found) if (d.host != mine) d];
      if (_devices!.length == 1) _pick(_devices!.first);
    });
  }

  void _pick(RemoteDevice d) {
    _picked = d;
    if (_saved != null && _saved!.$1.host == d.host) _code.text = _saved!.$2;
  }

  Future<void> _sync() async {
    final d = _picked;
    if (d == null || _code.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    final msg = await SyncService.syncWith(d, _code.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = msg;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(children: [Icon(Icons.sync), SizedBox(width: 10), Text('Synchroniser les favoris')]),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: RemoteControlServer.running ? _serverSide() : _phoneSide(),
        ),
      ),
      actions: [
        if (!RemoteControlServer.running)
          FilledButton.icon(
            onPressed: _busy || _picked == null ? null : _sync,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
            label: const Text('Synchroniser'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }

  /// PC / télé : le téléphone vient se synchroniser ici.
  Widget _serverSide() {
    return ValueListenableBuilder<DateTime?>(
      valueListenable: SyncService.last,
      builder: (context, last, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cet appareil est prêt. Sur ton téléphone (même Wi-Fi), ouvre ⋮ → '
            '« Synchroniser les favoris », choisis cet appareil et tape ce code :',
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              RemoteControlServer.code,
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: 10),
            ),
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<String?>(
            valueListenable: RemoteControlServer.address,
            builder: (_, ip, __) => Center(
              child: Text('Adresse : ${ip ?? '…'}', style: const TextStyle(color: Colors.grey)),
            ),
          ),
          const SizedBox(height: 14),
          Text('Dernière synchronisation : ${_ago(last)}'),
          const SizedBox(height: 8),
          const Text(
            'Ensuite c\'est automatique : le téléphone se synchronise à chaque '
            'ouverture de l\'appli quand ce PC est allumé. Films, séries, chaînes, '
            'bouquets épinglés et reprises de lecture ; un favori retiré d\'un côté '
            'est retiré de l\'autre.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  /// Téléphone : choix du PC / de la télé, puis code.
  Widget _phoneSide() {
    final devices = _devices;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Dernière synchronisation : ${_ago(SyncService.last.value)}'),
        const SizedBox(height: 12),
        if (devices == null)
          const Row(children: [
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 12),
            Text('Recherche du PC / de la télé sur le Wi-Fi…'),
          ])
        else if (devices.isEmpty) ...[
          const Text(
            'Aucun appareil trouvé. Ouvre l\'application sur le PC (ou la télé), '
            'sur le même Wi-Fi. Sur PC, Windows peut demander d\'autoriser '
            'l\'application sur le réseau privé : accepte.',
          ),
          const SizedBox(height: 8),
          TextButton.icon(onPressed: _search, icon: const Icon(Icons.refresh), label: const Text('Chercher à nouveau')),
        ] else ...[
          for (final d in devices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_picked?.host == d.host ? Icons.radio_button_checked : Icons.radio_button_unchecked),
              onTap: () => setState(() => _pick(d)),
              title: Text(d.name),
              subtitle: Text(d.host),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 4,
            decoration: const InputDecoration(
              labelText: 'Code affiché sur le PC / la télé',
              helperText: 'PC : bouton ⟳ « Synchroniser » en haut. Télé : Réglages → Télécommande.',
            ),
            onSubmitted: (_) => _sync(),
          ),
        ],
        if (_result != null) ...[
          const SizedBox(height: 12),
          Text(_result!, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ],
    );
  }
}
