import 'dart:async';

import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/widgets/subscription_account_card.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Ouvre le test de connexion.
Future<void> showConnectionTest(BuildContext context) {
  return showDialog(context: context, builder: (_) => const _ConnectionTestDialog());
}

enum _State { waiting, running, ok, warning, error }

class _Step {
  final String title;
  final IconData icon;
  _State state = _State.waiting;
  String detail = '';
  _Step(this.title, this.icon);
}

class _ConnectionTestDialog extends StatefulWidget {
  const _ConnectionTestDialog();

  @override
  State<_ConnectionTestDialog> createState() => _ConnectionTestDialogState();
}

class _ConnectionTestDialogState extends State<_ConnectionTestDialog> {
  late List<_Step> _steps;
  bool _running = false;
  String? _verdict;
  double? _internetMbps;
  double? _providerMbps;

  List<_Step> _freshSteps() => [
        _Step('Connexion internet', Icons.wifi),
        _Step('Serveur de ton fournisseur', Icons.dns),
        _Step('Ton abonnement', Icons.verified_user),
        _Step('Vitesse internet', Icons.speed),
        _Step('Vitesse depuis le fournisseur (chaîne TV)', Icons.live_tv),
        _Step('Affiches des films', Icons.image),
      ];

  @override
  void initState() {
    super.initState();
    _steps = _freshSteps();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (!mounted) return;
    setState(() {
      _running = true;
      _verdict = null;
      _internetMbps = null;
      _providerMbps = null;
      _steps = _freshSteps();
    });

    final internetOk = await _step(0, _testInternet);
    final serverOk = await _step(1, _testServer);
    if (serverOk) {
      await _step(2, _testAccount);
    } else {
      _set(2, _State.error, 'Impossible de vérifier : le serveur ne répond pas.');
    }
    if (internetOk) {
      await _step(3, _testInternetSpeed);
    } else {
      _set(3, _State.error, 'Pas de connexion internet.');
    }
    if (serverOk) {
      await _step(4, _testProviderSpeed);
    } else {
      _set(4, _State.error, 'Le serveur du fournisseur ne répond pas.');
    }

    await _step(5, _testImages);

    if (!mounted) return;
    setState(() {
      _running = false;
      _verdict = _buildVerdict(internetOk, serverOk);
    });
  }

  void _set(int i, _State s, String detail) {
    if (!mounted) return;
    setState(() {
      _steps[i].state = s;
      _steps[i].detail = detail;
    });
  }

  /// Lance une étape ; renvoie vrai si elle n'est pas en erreur.
  Future<bool> _step(int i, Future<(_State, String)> Function() test) async {
    _set(i, _State.running, 'Test en cours…');
    try {
      final r = await test();
      _set(i, r.$1, r.$2);
      return r.$1 != _State.error;
    } catch (e) {
      _set(i, _State.error, 'Erreur : $e');
      return false;
    }
  }

  // ---- Tests -----------------------------------------------------------

  /// Télécharge quelques affiches du catalogue et dit d'où vient le blocage.
  Future<(_State, String)> _testImages() async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return (_State.warning, 'Aucun abonnement ouvert.');
    final db = getIt<AppDatabase>();
    final rows = await (db.select(db.vodStreams)
          ..where((t) => t.playlistId.equals(playlist.id))
          ..limit(60))
        .get();
    final urls = rows.map((r) => r.streamIcon.trim()).where((u) => u.startsWith('http')).toList();
    if (urls.isEmpty) {
      return (_State.warning, 'Ton fournisseur ne donne pas d\'affiches pour ces films.');
    }
    final hosts = <String, (int ok, int fail, String why)>{};
    for (final u in urls.take(6)) {
      final host = Uri.tryParse(u)?.host ?? '?';
      final prev = hosts[host] ?? (0, 0, '');
      try {
        final res = await http.get(Uri.parse(u)).timeout(const Duration(seconds: 8));
        final isImage = (res.headers['content-type'] ?? '').startsWith('image') || res.bodyBytes.length > 2000;
        hosts[host] = res.statusCode == 200 && isImage
            ? (prev.$1 + 1, prev.$2, prev.$3)
            : (prev.$1, prev.$2 + 1, 'réponse ${res.statusCode}');
      } on TimeoutException {
        hosts[host] = (prev.$1, prev.$2 + 1, 'pas de réponse');
      } catch (e) {
        hosts[host] = (prev.$1, prev.$2 + 1, 'bloqué');
      }
    }
    final bad = hosts.entries.where((e) => e.value.$1 == 0).toList();
    final detail = hosts.entries
        .map((e) => '${e.key} : ${e.value.$1} OK / ${e.value.$2} échec${e.value.$3.isEmpty ? '' : ' (${e.value.$3})'}')
        .join('\n');
    if (bad.isEmpty) return (_State.ok, 'Les affiches se téléchargent.\n$detail');
    return (
      _State.error,
      'Affiches bloquées.\n$detail\nSi tu es sur les données mobiles, essaie en Wi-Fi '
          '(ou l\'inverse) : certains opérateurs bloquent ces sites.'
    );
  }

  Future<(_State, String)> _testInternet() async {
    final sw = Stopwatch()..start();
    try {
      final res = await http
          .get(Uri.parse('https://www.google.com/generate_204'))
          .timeout(const Duration(seconds: 8));
      sw.stop();
      if (res.statusCode == 204 || res.statusCode == 200) {
        final ms = sw.elapsedMilliseconds;
        return (ms > 800 ? _State.warning : _State.ok, 'Connecté · temps de réponse $ms ms');
      }
      return (_State.warning, 'Réponse inhabituelle (${res.statusCode})');
    } on TimeoutException {
      return (_State.error, 'Pas de réponse en 8 s : vérifie ta box / ton Wi-Fi.');
    } catch (_) {
      return (_State.error, 'Pas de connexion internet.');
    }
  }

  Future<(_State, String)> _testServer() async {
    final p = AppState.currentPlaylist;
    if (p == null || p.url == null) return (_State.error, 'Aucun abonnement ouvert.');
    final sw = Stopwatch()..start();
    try {
      final res = await http
          .get(Uri.parse('${p.url}/player_api.php').replace(
            queryParameters: {'username': p.username ?? '', 'password': p.password ?? ''},
          ))
          .timeout(const Duration(seconds: 12));
      sw.stop();
      final ms = sw.elapsedMilliseconds;
      if (res.statusCode == 200) {
        return (
          ms > 2000 ? _State.warning : _State.ok,
          'Le serveur répond · $ms ms${ms > 2000 ? ' (lent : le fournisseur est peut-être surchargé)' : ''}',
        );
      }
      return (_State.error, 'Le serveur répond avec une erreur ${res.statusCode}.');
    } on TimeoutException {
      return (_State.error, 'Le serveur ne répond pas (plus de 12 s). Panne ou surcharge chez le fournisseur.');
    } catch (_) {
      return (_State.error, 'Serveur injoignable. Adresse changée, panne, ou blocage par ton opérateur.');
    }
  }

  Future<(_State, String)> _testAccount() async {
    final p = AppState.currentPlaylist!;
    final s = await checkXtreamAccount(p.url ?? '', p.username ?? '', p.password ?? '');
    if (!s.ok) return (_State.error, s.error ?? 'Code refusé ou abonnement expiré.');
    final parts = <String>[];
    if (s.expires != null) {
      final days = s.expires!.difference(DateTime.now()).inDays;
      parts.add(days >= 0 ? 'expire dans $days jours' : 'EXPIRÉ');
    }
    if (s.maxConnections != null) {
      parts.add('appareils : ${s.activeConnections ?? 0}/${s.maxConnections}');
    }
    final full = s.maxConnections != null && (s.activeConnections ?? 0) >= s.maxConnections!;
    if (full) {
      parts.add('le maximum est atteint : un autre appareil utilise ton code');
    }
    return (full ? _State.warning : _State.ok, 'Actif · ${parts.join(' · ')}');
  }

  /// Télécharge pendant [seconds] secondes et renvoie le débit en Mbit/s.
  Future<double?> _measure(Uri uri, {int seconds = 6}) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', uri);
      final res = await client.send(req).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 400) return null;
      var bytes = 0;
      final sw = Stopwatch()..start();
      final done = Completer<void>();
      late StreamSubscription<List<int>> sub;
      sub = res.stream.listen(
        (chunk) {
          bytes += chunk.length;
          if (sw.elapsed.inSeconds >= seconds && !done.isCompleted) {
            done.complete();
          }
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        onError: (_) {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
      await done.future.timeout(Duration(seconds: seconds + 4), onTimeout: () {});
      await sub.cancel();
      final secs = sw.elapsedMilliseconds / 1000;
      if (secs <= 0 || bytes == 0) return null;
      return bytes * 8 / secs / 1000000;
    } finally {
      client.close();
    }
  }

  Future<(_State, String)> _testInternetSpeed() async {
    final mbps = await _measure(
      Uri.parse('https://speed.cloudflare.com/__down?bytes=200000000'),
    );
    if (mbps == null) return (_State.warning, 'Mesure impossible.');
    _internetMbps = mbps;
    return (
      mbps < 10 ? _State.warning : _State.ok,
      '${mbps.toStringAsFixed(1)} Mbit/s · ${_quality(mbps)}',
    );
  }

  Future<(_State, String)> _testProviderSpeed() async {
    final p = AppState.currentPlaylist!;
    final lives = await getIt<AppDatabase>().getLiveStreams(p.id);
    if (lives.isEmpty) return (_State.warning, 'Aucune chaîne pour faire le test.');
    final live = lives.first;
    final mbps = await _measure(
      Uri.parse('${p.url}/${p.username}/${p.password}/${live.streamId}'),
      seconds: 7,
    );
    if (mbps == null) {
      return (_State.error, 'La chaîne « ${live.name} » ne démarre pas : problème chez le fournisseur.');
    }
    _providerMbps = mbps;
    // Une chaîne n'envoie que son propre débit : au-dessus de ~3 Mbit/s,
    // le flux arrive normalement.
    return (
      mbps < 2 ? _State.warning : _State.ok,
      '${mbps.toStringAsFixed(1)} Mbit/s reçus sur « ${live.name} »'
          '${mbps < 2 ? ' : trop faible, les vidéos vont couper' : ''}',
    );
  }

  String _quality(double mbps) {
    if (mbps >= 25) return 'suffisant pour la 4K';
    if (mbps >= 10) return 'suffisant pour le Full HD';
    if (mbps >= 5) return 'suffisant pour la HD, juste pour le Full HD';
    return 'trop faible pour la HD : risque de coupures';
  }

  String _buildVerdict(bool internetOk, bool serverOk) {
    if (!internetOk) {
      return 'Le problème vient de ta connexion internet (box, Wi-Fi ou câble), pas de l\'application.';
    }
    if (!serverOk) {
      return 'Ta connexion internet marche, mais le serveur de ton fournisseur ne répond pas. '
          'C\'est une panne ou une surcharge chez lui : réessaie plus tard ou contacte-le.';
    }
    final account = _steps[2];
    if (account.state == _State.error) {
      return 'Le serveur répond, mais ton code est refusé ou expiré : entre ton nouveau code '
          '(clic sur ton profil → Nouveau mois).';
    }
    if (_steps[4].state == _State.error) {
      return 'Le serveur répond et ton abonnement est actif, mais les chaînes ne démarrent pas : '
          'problème côté fournisseur. Contacte-le.';
    }
    if ((_internetMbps ?? 100) < 5) {
      return 'Tout marche, mais ta connexion est lente : préfère les versions HD ou SD aux versions 4K.';
    }
    if (account.state == _State.warning) {
      return 'Tout marche, mais un autre appareil utilise ton code en même temps : '
          'c\'est souvent ce qui fait couper la lecture.';
    }
    final p = _providerMbps;
    return 'Tout fonctionne : internet, serveur et abonnement'
        '${p != null ? ' (le fournisseur envoie ${p.toStringAsFixed(1)} Mbit/s)' : ''}. '
        'Si une vidéo précise ne marche pas, essaie une autre version (HD au lieu de 4K).';
  }

  // ---- Affichage ---------------------------------------------------------

  Widget _stateIcon(_State s) {
    switch (s) {
      case _State.waiting:
        return const Icon(Icons.radio_button_unchecked, color: Colors.grey);
      case _State.running:
        return const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2));
      case _State.ok:
        return const Icon(Icons.check_circle, color: Colors.green);
      case _State.warning:
        return const Icon(Icons.warning_amber, color: Colors.orange);
      case _State.error:
        return const Icon(Icons.cancel, color: Colors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.network_check),
          SizedBox(width: 10),
          Text('Test de connexion'),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in _steps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(s.icon),
                  title: Text(s.title),
                  subtitle: s.detail.isEmpty ? null : Text(s.detail),
                  trailing: _stateIcon(s.state),
                ),
              if (_verdict != null) ...[
                const Divider(),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lightbulb_outline),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_verdict!)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _running ? null : _run,
          child: const Text('Refaire le test'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
