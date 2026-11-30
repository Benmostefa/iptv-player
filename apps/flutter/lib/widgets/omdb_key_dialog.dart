import 'package:another_iptv_player/services/omdb_service.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Saisie de la clé OMDb (gratuite) pour afficher la note IMDb.
Future<bool> showOmdbKeyDialog(BuildContext context) async {
  final current = await OmdbService.instance.getApiKey();
  if (!context.mounted) return false;
  final controller = TextEditingController(text: current ?? '');
  String? error;
  var checking = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Note IMDb'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pour afficher la note IMDb sur les fiches, il faut une clé '
              'gratuite OMDb (1 000 fiches par jour) :\n'
              '1. Ouvre omdbapi.com → API Key → FREE\n'
              '2. Mets ton e-mail, la clé arrive par e-mail (pense à cliquer '
              'sur le lien d\'activation)\n'
              '3. Colle la clé ici.',
              style: TextStyle(fontSize: 13),
            ),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse('https://www.omdbapi.com/apikey.aspx'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Ouvrir omdbapi.com'),
            ),
            TextField(
              controller: controller,
              decoration: InputDecoration(labelText: 'Clé OMDb', errorText: error),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: checking ? null : () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: checking
                ? null
                : () async {
                    final key = controller.text.trim();
                    if (key.isEmpty) {
                      await OmdbService.instance.setApiKey(null);
                      if (ctx.mounted) Navigator.pop(ctx, false);
                      return;
                    }
                    setState(() {
                      checking = true;
                      error = null;
                    });
                    final valid = await OmdbService.instance.testKey(key);
                    if (!valid) {
                      setState(() {
                        checking = false;
                        error = 'Clé refusée (pas encore activée ?)';
                      });
                      return;
                    }
                    await OmdbService.instance.setApiKey(key);
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    ),
  );
  return ok ?? false;
}
