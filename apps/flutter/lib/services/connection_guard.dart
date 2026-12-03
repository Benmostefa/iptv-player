import 'dart:convert';

import 'package:another_iptv_player/services/app_state.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Avant de lancer une lecture : prévient si l'abonnement est déjà utilisé
/// sur un autre appareil (limite d'écrans du fournisseur), au lieu d'une
/// coupure sans explication.
class ConnectionGuard {
  ConnectionGuard._();

  /// Fin de la dernière lecture sur cet appareil : le fournisseur la compte
  /// encore quelques instants, on ne prévient donc pas juste après.
  static DateTime? lastPlaybackEnd;

  /// true = lancer la lecture, false = l'utilisateur annule.
  static Future<bool> confirm(BuildContext context) async {
    final last = lastPlaybackEnd;
    if (last != null && DateTime.now().difference(last) < const Duration(seconds: 90)) return true;
    final p = AppState.currentPlaylist;
    if (p == null || p.url == null || p.username == null) return true;
    int? active;
    int? max;
    try {
      var base = p.url!.trim();
      while (base.endsWith('/')) {
        base = base.substring(0, base.length - 1);
      }
      final uri = Uri.parse('$base/player_api.php')
          .replace(queryParameters: {'username': p.username!, 'password': p.password ?? ''});
      final res = await http.get(uri).timeout(const Duration(seconds: 4));
      final data = json.decode(utf8.decode(res.bodyBytes));
      final info = data is Map ? data['user_info'] : null;
      if (info is Map) {
        active = int.tryParse('${info['active_cons'] ?? ''}');
        max = int.tryParse('${info['max_connections'] ?? ''}');
      }
    } catch (_) {
      return true; // pas de réponse rapide : on n'empêche rien
    }
    if (active == null || max == null || max <= 0 || active < max) return true;
    if (!context.mounted) return true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.devices_other, size: 36),
        title: const Text('Abonnement déjà utilisé'),
        content: Text(
          max == 1
              ? 'Ton abonnement autorise 1 seul écran à la fois, et il est déjà en lecture '
                  'sur un autre appareil (télé, téléphone ou PC).\n\n'
                  'Si tu lances quand même, une des deux lectures risque d\'être coupée.'
              : 'Ton abonnement autorise $max écrans à la fois et les $active sont déjà utilisés.\n\n'
                  'Si tu lances quand même, une des lectures risque d\'être coupée.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lancer quand même')),
        ],
      ),
    );
    return go ?? false;
  }
}
