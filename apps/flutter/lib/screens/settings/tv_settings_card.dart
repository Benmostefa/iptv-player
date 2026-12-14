import 'package:another_iptv_player/screens/live_tv_screen.dart';
import 'dart:io';

import 'package:another_iptv_player/screens/remote_screen.dart';
import 'package:another_iptv_player/services/remote_control.dart';
import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:another_iptv_player/services/weather_service.dart';
import 'package:flutter/material.dart';

/// Réglages : mode TV, heure et météo, télécommande.
class TvSettingsCard extends StatefulWidget {
  const TvSettingsCard({super.key});

  @override
  State<TvSettingsCard> createState() => _TvSettingsCardState();
}

class _TvSettingsCardState extends State<TvSettingsCard> {
  Widget _choice(String value, ValueChanged<String> onChanged) {
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: 'auto', label: Text('Auto')),
        ButtonSegment(value: 'on', label: Text('Oui')),
        ButtonSegment(value: 'off', label: Text('Non')),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }

  /// Texte puis choix Auto / Oui / Non en dessous (tient sur téléphone).
  Widget _row(String title, Widget subtitle, Widget choice, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            DefaultTextStyle.merge(style: Theme.of(context).textTheme.bodySmall, child: subtitle),
            const SizedBox(height: 6),
            choice,
          ],
        ),
      ),
    );
  }

  Future<void> _pickCity() async {
    final picked = await showDialog<Object>(context: context, builder: (_) => const _CityDialog());
    if (picked == null) return;
    await WeatherService.setCity(picked is CityChoice ? picked : null);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final phone = Platform.isAndroid || Platform.isIOS;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ListTile(
              leading: Icon(Icons.tv),
              title: Text('Télé et télécommande', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            _row(
              'Mode TV',
              Text(TvMode.detected
                  ? 'Télé reconnue : navigation avec la télécommande'
                  : 'Navigation avec les flèches et OK, contour sur l\'élément choisi'),
              _choice(TvMode.choice, (v) async {
                await TvMode.setChoice(v);
                await RemoteControlServer.startIfEnabled();
                if (mounted) setState(() {});
              }),
            ),
            FutureBuilder<bool>(
              future: LiveTvScreen.startOnLaunch(),
              builder: (_, snap) => SwitchListTile(
                title: const Text('Télé : démarrer sur la dernière chaîne'),
                subtitle: const Text('À chaque lancement, la TV en direct s\'ouvre en plein écran'),
                value: snap.data ?? true,
                onChanged: (v) async {
                  await LiveTvScreen.setStartOnLaunch(v);
                  if (mounted) setState(() {});
                },
              ),
            ),
            if (TvMode.isTv)
              ListTile(
                leading: const Icon(Icons.live_tv),
                title: const Text('Ouvrir la TV en direct'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LiveTvScreen())),
              ),
            _row(
              'Heure et météo en haut',
              Text('Ville : ${WeatherService.cityName ?? 'automatique (d\'après ta connexion)'}  —  touche ici pour la changer'),
              _choice(WeatherService.showChoice.value, (v) async {
                await WeatherService.setShow(v);
                if (mounted) setState(() {});
              }),
              onTap: _pickCity,
            ),
            _row(
              'Recevoir la télécommande du téléphone',
              ValueListenableBuilder<String?>(
                valueListenable: RemoteControlServer.address,
                builder: (_, ip, __) => ip == null
                    ? const Text('Désactivé')
                    : ValueListenableBuilder<int>(
                        valueListenable: RemoteControlServer.clients,
                        builder: (_, n, __) => Text(
                          'Code : ${RemoteControlServer.code}   ·   Adresse : $ip'
                          '${n > 0 ? '   ·   téléphone connecté' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
              ),
              _choice(RemoteControlServer.choice, (v) async {
                await RemoteControlServer.setChoice(v);
                if (mounted) setState(() {});
              }),
            ),
            if (phone)
              ListTile(
                leading: const Icon(Icons.settings_remote),
                title: const Text('Utiliser ce téléphone comme télécommande'),
                subtitle: const Text('Pour piloter la télé ou le PC sur le même Wi-Fi'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemoteScreen())),
              ),
          ],
        ),
      ),
    );
  }
}

/// Choix de la ville de la météo. Renvoie une CityChoice, ou 'auto'.
class _CityDialog extends StatefulWidget {
  const _CityDialog();

  @override
  State<_CityDialog> createState() => _CityDialogState();
}

class _CityDialogState extends State<_CityDialog> {
  final _c = TextEditingController();
  List<CityChoice> _results = const [];
  bool _loading = false;

  Future<void> _search() async {
    setState(() => _loading = true);
    final r = await WeatherService.searchCity(_c.text);
    if (mounted) {
      setState(() {
        _results = r;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ville de la météo'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _c,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Nom de la ville',
                suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search),
              ),
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 8),
            if (_loading) const LinearProgressIndicator(),
            for (final c in _results)
              ListTile(dense: true, title: Text(c.name), onTap: () => Navigator.pop(context, c)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, 'auto'), child: const Text('Automatique')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      ],
    );
  }
}
