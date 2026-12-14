import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/backup_service.dart';
import 'package:another_iptv_player/services/remote_control.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Synchronisation des favoris (films, séries, chaînes, bouquets épinglés,
/// listes, reprises de lecture) entre le téléphone et le PC / la télé,
/// directement sur le Wi-Fi de la maison : rien ne passe par internet.
///
/// Le téléphone se connecte au PC (ou à la télé) avec le même code que la
/// télécommande ; chacun envoie ses données et garde l'union des deux.
/// Un favori retiré d'un côté est retiré de l'autre.
class SyncService {
  SyncService._();

  static const _kDevice = 'sync_device_v1';
  static const _kLast = 'sync_last_v1';

  /// Augmente à chaque synchronisation qui a changé quelque chose :
  /// les écrans de favoris se rechargent.
  static final ValueNotifier<int> changed = ValueNotifier(0);

  /// Dernière synchronisation réussie (affichée dans la fenêtre).
  static final ValueNotifier<DateTime?> last = ValueNotifier(null);

  static bool _busy = false;
  static DateTime? _lastAuto;

  static Future<void> init() async {
    BackupService.watchRemovals();
    try {
      final p = await SharedPreferences.getInstance();
      last.value = DateTime.tryParse(p.getString(_kLast) ?? '');
    } catch (_) {}
  }

  // ---- Côté PC / télé (serveur) ---------------------------------------------

  /// Reçoit les données du téléphone, les fusionne et renvoie les siennes.
  static Future<void> handleIncoming(Map<String, dynamic> theirs, WebSocket ws) async {
    try {
      final mine = await BackupService.snapshot();
      ws.add(json.encode({'syncReply': mine}));
      final (added, _, removed) = await BackupService.merge(theirs);
      await _saveLast();
      if (added + removed > 0) changed.value++;
    } catch (e) {
      try {
        ws.add(json.encode({'syncError': '$e'}));
      } catch (_) {}
    }
  }

  // ---- Côté téléphone (client) ----------------------------------------------

  /// Appareil mémorisé pour la synchronisation automatique.
  static Future<(RemoteDevice, String)?> savedDevice() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kDevice);
    if (raw != null) {
      try {
        final j = json.decode(raw) as Map;
        return (RemoteDevice('${j['name']}', '${j['host']}', (j['port'] as num).toInt()), '${j['code']}');
      } catch (_) {}
    }
    return RemoteControlClient.last();
  }

  static Future<void> forget() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kDevice);
  }

  /// Synchronise avec [d]. Renvoie un message pour l'utilisateur.
  static Future<String> syncWith(RemoteDevice d, String code) async {
    if (AppState.currentPlaylist == null) return 'Ouvre d\'abord ton abonnement.';
    if (_busy) return 'Synchronisation déjà en cours…';
    _busy = true;
    WebSocket? ws;
    try {
      ws = await WebSocket.connect('ws://${d.host}:${d.port}/ws?code=$code')
          .timeout(const Duration(seconds: 6));
      final reply = Completer<Map<String, dynamic>>();
      ws.listen((msg) {
        try {
          final j = json.decode(msg as String);
          if (j is Map && j['syncReply'] is Map && !reply.isCompleted) {
            reply.complete(Map<String, dynamic>.from(j['syncReply'] as Map));
          } else if (j is Map && j['syncError'] != null && !reply.isCompleted) {
            reply.completeError(Exception('${j['syncError']}'));
          }
        } catch (_) {}
      }, onDone: () {
        if (!reply.isCompleted) reply.completeError(Exception('connexion fermée'));
      }, onError: (_) {});
      ws.add(json.encode({'sync': await BackupService.snapshot()}));
      final theirs = await reply.future.timeout(const Duration(seconds: 40));
      final (added, hist, removed) = await BackupService.merge(theirs);
      final p = await SharedPreferences.getInstance();
      await p.setString(_kDevice, json.encode({'name': d.name, 'host': d.host, 'port': d.port, 'code': code}));
      await _saveLast();
      if (added + removed + hist > 0) changed.value++;
      final parts = <String>[
        if (added > 0) '$added favori${added > 1 ? 's' : ''} reçu${added > 1 ? 's' : ''}',
        if (removed > 0) '$removed retiré${removed > 1 ? 's' : ''}',
        if (hist > 0) '$hist reprise${hist > 1 ? 's' : ''} de lecture',
      ];
      return parts.isEmpty
          ? 'Synchronisé avec ${d.name} : tout était déjà à jour.'
          : 'Synchronisé avec ${d.name} : ${parts.join(', ')}.';
    } on WebSocketException {
      return 'Code refusé. Vérifie le code affiché sur le PC / la télé.';
    } on TimeoutException {
      return 'L\'appareil ne répond pas. Il doit être allumé, l\'application ouverte, sur le même Wi-Fi.';
    } catch (e) {
      return 'Synchronisation impossible : $e';
    } finally {
      _busy = false;
      try {
        await ws?.close();
      } catch (_) {}
    }
  }

  /// Synchronisation discrète (démarrage, retour dans l'appli) avec
  /// l'appareil déjà associé. Au plus une fois toutes les 2 minutes.
  static Future<void> autoSync() async {
    if (RemoteControlServer.running) return; // le PC / la télé attend le téléphone
    final now = DateTime.now();
    if (_lastAuto != null && now.difference(_lastAuto!) < const Duration(minutes: 2)) return;
    _lastAuto = now;
    final saved = await savedDevice();
    if (saved == null) return;
    final msg = await syncWith(saved.$1, saved.$2);
    debugPrint('Synchro auto : $msg');
  }

  static Future<void> _saveLast() async {
    last.value = DateTime.now();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kLast, last.value!.toIso8601String());
    } catch (_) {}
  }
}
