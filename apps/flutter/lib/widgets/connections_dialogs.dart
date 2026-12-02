import 'dart:async';

import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/services/fanart_service.dart';
import 'package:another_iptv_player/services/trakt_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> _open(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

// ---------------------------------------------------------------- Fanart.tv

Future<bool> showFanartKeyDialog(BuildContext context) async {
  final current = await FanartService.instance.getApiKey();
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (_) => _FanartDialog(initial: current ?? ''),
      ) ??
      false;
}

class _FanartDialog extends StatefulWidget {
  final String initial;
  const _FanartDialog({required this.initial});

  @override
  State<_FanartDialog> createState() => _FanartDialogState();
}

class _FanartDialogState extends State<_FanartDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);
  bool _checking = false;
  String? _error;

  Future<void> _save() async {
    final key = _ctrl.text.trim();
    if (key.isEmpty) {
      await FanartService.instance.setApiKey(null);
      if (mounted) Navigator.pop(context, true);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await FanartService.instance.testKey(key);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _checking = false;
        _error = 'Clé refusée par Fanart.tv. Vérifie-la.';
      });
      return;
    }
    await FanartService.instance.setApiKey(key);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Images HD (Fanart.tv)'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Logos transparents et fonds d\'écran en haute qualité pour les films, sagas et séries.\n\n'
              '1. Crée un compte gratuit sur fanart.tv\n'
              '2. Ouvre la page « Get an API key » et copie ta clé (Personal API Key)\n'
              '3. Colle-la ci-dessous',
            ),
            TextButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: const Text('Ouvrir fanart.tv/get-an-api-key'),
              onPressed: () => _open('https://fanart.tv/get-an-api-key/'),
            ),
            TextField(
              controller: _ctrl,
              decoration: InputDecoration(
                labelText: 'Clé Fanart.tv',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _checking ? null : () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _checking ? null : _save,
          child: _checking
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- Trakt

Future<void> showTraktDialog(BuildContext context) async {
  final (id, secret) = await TraktService.credentials();
  final connected = await TraktService.isConnected;
  final user = await TraktService.userName;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _TraktDialog(
      clientId: id ?? '',
      clientSecret: secret ?? '',
      connected: connected,
      user: user,
    ),
  );
}

class _TraktDialog extends StatefulWidget {
  final String clientId;
  final String clientSecret;
  final bool connected;
  final String? user;
  const _TraktDialog({
    required this.clientId,
    required this.clientSecret,
    required this.connected,
    this.user,
  });

  @override
  State<_TraktDialog> createState() => _TraktDialogState();
}

class _TraktDialogState extends State<_TraktDialog> {
  late final _id = TextEditingController(text: widget.clientId);
  late final _secret = TextEditingController(text: widget.clientSecret);
  late bool _connected = widget.connected;
  late String? _user = widget.user;
  TraktDeviceCode? _code;
  bool _busy = false;
  bool _closed = false;
  String? _message;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  Future<void> _connect() async {
    if (_id.text.trim().isEmpty || _secret.text.trim().isEmpty) {
      setState(() => _message = 'Colle d\'abord le Client ID et le Client Secret.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    await TraktService.setCredentials(_id.text, _secret.text);
    final code = await TraktService.startDeviceLogin();
    if (!mounted) return;
    if (code == null) {
      setState(() {
        _busy = false;
        _message = 'Trakt refuse le Client ID. Vérifie-le (et la connexion internet).';
      });
      return;
    }
    setState(() => _code = code);
    _open(code.url);
    final ok = await TraktService.waitForLogin(code, cancelled: () => _closed);
    if (!mounted) return;
    final user = await TraktService.userName;
    setState(() {
      _busy = false;
      _code = null;
      _connected = ok;
      _user = user;
      _message = ok ? 'Connecté ! La synchronisation commence.' : 'Connexion annulée ou code expiré. Réessaie.';
    });
  }

  Future<void> _syncNow() async {
    setState(() => _busy = true);
    final n = await TraktSync.pullPlayback(force: true);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = n == 0 ? 'Tout est déjà à jour.' : '$n film(s) en cours récupéré(s) depuis Trakt.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Trakt : synchronisation'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_connected) ...[
                Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Connecté${_user != null ? ' : $_user' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '• Où tu en es dans tes films est envoyé à Trakt et repris sur tes autres appareils.\n'
                  '• Accueil : « Ma liste Trakt » et « Recommandé pour toi ».',
                ),
              ] else if (_code != null) ...[
                const Text('Sur la page qui vient de s\'ouvrir (trakt.tv/activate), saisis ce code :'),
                const SizedBox(height: 12),
                Center(
                  child: SelectableText(
                    _code!.userCode,
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 6),
                  ),
                ),
                Center(
                  child: TextButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Copier le code'),
                    onPressed: () => Clipboard.setData(ClipboardData(text: _code!.userCode)),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: () => _open(_code!.url),
                    child: Text(_code!.url),
                  ),
                ),
                const SizedBox(height: 8),
                const Row(
                  children: [
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 10),
                    Text('En attente de ta validation…'),
                  ],
                ),
              ] else ...[
                const Text(
                  'Trakt garde ce que tu regardes et où tu en es, et le partage entre ton PC et ton téléphone. '
                  'Il propose aussi des recommandations selon tes goûts.\n\n'
                  '1. Crée un compte gratuit sur trakt.tv\n'
                  '2. Crée une « application » (bouton ci-dessous) :\n'
                  '    • Name : IPTV Player\n'
                  '    • Redirect uri : urn:ietf:wg:oauth:2.0:oob\n'
                  '    • puis « Save App »\n'
                  '3. Copie le Client ID et le Client Secret ici, puis « Connecter »',
                ),
                TextButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Créer l\'application sur trakt.tv'),
                  onPressed: () => _open('https://trakt.tv/oauth/applications/new'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _id,
                  decoration: const InputDecoration(labelText: 'Client ID', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _secret,
                  decoration: const InputDecoration(labelText: 'Client Secret', border: OutlineInputBorder()),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!, style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_connected) ...[
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    await TraktService.disconnect();
                    if (mounted) setState(() => _connected = false);
                  },
            child: const Text('Déconnecter'),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _syncNow,
            child: const Text('Synchroniser maintenant'),
          ),
        ] else if (_code == null)
          FilledButton(
            onPressed: _busy ? null : _connect,
            child: const Text('Connecter'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}


/// Bouton « Ma liste Trakt » (visible seulement si Trakt est connecté).
class TraktWatchlistButton extends StatefulWidget {
  final Future<int?> Function() tmdbId;
  final bool isTv;
  const TraktWatchlistButton({super.key, required this.tmdbId, required this.isTv});

  @override
  State<TraktWatchlistButton> createState() => _TraktWatchlistButtonState();
}

class _TraktWatchlistButtonState extends State<TraktWatchlistButton> {
  late final Future<bool> _connected = TraktService.isConnected;
  bool _busy = false;
  bool _added = false;

  Future<void> _add() async {
    setState(() => _busy = true);
    final id = await widget.tmdbId();
    final ok = id != null && await TraktService.addToWatchlist(id, isTv: widget.isTv);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _added = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'Ajouté à ta liste Trakt' : 'Impossible d\'ajouter à Trakt pour le moment'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _connected,
      builder: (context, snap) {
        if (snap.data != true) return const SizedBox.shrink();
        return OutlinedButton.icon(
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_added ? Icons.bookmark_added : Icons.bookmark_add_outlined),
          label: Text(_added ? 'Dans ma liste Trakt' : 'Ma liste Trakt'),
          onPressed: _busy || _added ? null : _add,
        );
      },
    );
  }
}
