import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:another_iptv_player/services/event_bus.dart';
import 'package:another_iptv_player/services/sync_service.dart';
import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:another_iptv_player/utils/mouse_navigation.dart';
import 'package:another_iptv_player/widgets/tv_tap.dart';
import 'package:another_iptv_player/widgets/tv_player_controls.dart';
import 'package:another_iptv_player/repositories/favorites_repository.dart';
import 'package:another_iptv_player/utils/navigate_by_content_type.dart';
import 'package:another_iptv_player/widgets/watch_history/favorites_section.dart';
import 'package:another_iptv_player/screens/live_tv_screen.dart';
import 'package:another_iptv_player/models/content_type.dart' as model;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _httpPort = 8642;
const _udpPort = 8643;
const _discover = 'IPTVPLAYER_DISCOVER';

/// Côté télé (ou PC) : reçoit les commandes du téléphone sur le Wi-Fi.
/// Le téléphone doit donner le code à 4 chiffres affiché dans Réglages.
class RemoteControlServer {
  RemoteControlServer._();

  static const _kChoice = 'remote_server_v1'; // auto | on | off
  static const _kCode = 'remote_code_v1';

  static HttpServer? _http;
  static RawDatagramSocket? _udp;
  static String code = '';
  static String choice = 'auto';
  static final ValueNotifier<String?> address = ValueNotifier(null);
  static final ValueNotifier<int> clients = ValueNotifier(0);

  static bool get running => _http != null;

  static Future<void> startIfEnabled() async {
    try {
      final p = await SharedPreferences.getInstance();
      choice = p.getString(_kChoice) ?? 'auto';
      code = p.getString(_kCode) ?? '';
      if (code.isEmpty) {
        code = (1000 + Random.secure().nextInt(9000)).toString();
        await p.setString(_kCode, code);
      }
      // Automatique : allumé sur la télé et sur le PC (télécommande et
      // synchronisation des favoris depuis le téléphone).
      final desktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
      final on = choice == 'on' || (choice == 'auto' && (TvMode.isTv || desktop));
      if (on) {
        await start();
      } else {
        await stop();
      }
    } catch (e) {
      debugPrint('Télécommande : $e');
    }
  }

  static Future<void> setChoice(String c) async {
    choice = c;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kChoice, c);
    await startIfEnabled();
  }

  static Future<String?> localIp() async {
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      String? best;
      for (final i in ifs) {
        for (final a in i.addresses) {
          final ip = a.address;
          if (ip.startsWith('192.168.') || ip.startsWith('10.') || ip.startsWith('172.')) return ip;
          best ??= ip;
        }
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  static Future<void> start() async {
    if (_http != null) return;
    try {
      _http = await HttpServer.bind(InternetAddress.anyIPv4, _httpPort, shared: true);
      _http!.listen(_onRequest, onError: (_) {});
      address.value = await localIp();
    } catch (e) {
      debugPrint('Télécommande (serveur) : $e');
      _http = null;
      return;
    }
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _udpPort, reuseAddress: true);
      _udp!.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final d = _udp?.receive();
        if (d == null || utf8.decode(d.data, allowMalformed: true) != _discover) return;
        final name = TvMode.isTv ? 'Télé' : (Platform.isWindows ? 'PC' : Platform.operatingSystem);
        final reply = json.encode({'app': 'iptvplayer', 'name': '$name (${Platform.localHostname})', 'port': _httpPort});
        _udp?.send(utf8.encode(reply), d.address, d.port);
      });
    } catch (e) {
      debugPrint('Télécommande (découverte) : $e');
    }
  }

  static Future<void> stop() async {
    await _http?.close(force: true);
    _http = null;
    _udp?.close();
    _udp = null;
    address.value = null;
    clients.value = 0;
  }

  static Future<void> _onRequest(HttpRequest req) async {
    if (req.uri.path == '/ping') {
      req.response
        ..headers.contentType = ContentType.json
        ..write(json.encode({'app': 'iptvplayer', 'name': Platform.localHostname}));
      await req.response.close();
      return;
    }
    if (req.uri.path != '/ws' || !WebSocketTransformer.isUpgradeRequest(req)) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    if (req.uri.queryParameters['code'] != code) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }
    final ws = await WebSocketTransformer.upgrade(req);
    clients.value++;
    ws.listen(
      (msg) {
        try {
          final m = json.decode(msg as String);
          if (m is Map) _handle(Map<String, dynamic>.from(m), ws);
        } catch (_) {}
      },
      onDone: () => clients.value = max(0, clients.value - 1),
      onError: (_) {},
    );
  }

  // ---- Exécution des commandes ---------------------------------------------

  static void _handle(Map<String, dynamic> m, WebSocket ws) {
    if (m['q'] == 'favorites') {
      _sendFavorites(ws);
      return;
    }
    if (m['sync'] is Map) {
      SyncService.handleIncoming(Map<String, dynamic>.from(m['sync'] as Map), ws);
      return;
    }
    if (m['play'] is Map) {
      _play(Map<String, dynamic>.from(m['play'] as Map));
      return;
    }
    final key = m['k'] as String?;
    final player = m['p'] as String?;
    final text = m['t'] as String?;
    if (player != null) {
      EventBus().emit('remote_player', player);
      return;
    }
    if (text != null) {
      _text(text, m['v'] as String?);
      return;
    }
    if (key == null) return;
    final node = FocusManager.instance.primaryFocus;
    // TV en direct ouverte : elle gère toutes les touches (bouquets, chaînes).
    if (LiveTvScreen.isOpen && key != 'home') {
      EventBus().emit('remote_player', key);
      return;
    }
    // Lecteur ouvert : il gère lui-même OK, flèches et Menu.
    if (TvPlayerKeys.isOpen && key != 'back' && key != 'home') {
      EventBus().emit('remote_player', key);
      return;
    }
    switch (key) {
      case 'up':
      case 'down':
      case 'left':
      case 'right':
        _move(switch (key) {
          'up' => TraversalDirection.up,
          'down' => TraversalDirection.down,
          'left' => TraversalDirection.left,
          _ => TraversalDirection.right,
        });
      case 'ok':
        final ctx = node?.context;
        if (ctx != null) Actions.maybeInvoke(ctx, const ActivateIntent());
      case 'back':
        appNavigatorKey.currentState?.maybePop();
      case 'home':
        appNavigatorKey.currentState?.popUntil((r) => r.isFirst);
      case 'menu':
        final ctx = node?.context;
        if (ctx != null) Actions.maybeInvoke(ctx, const TvMenuIntent());
    }
  }

  /// Chaînes favorites (et films / séries favoris) envoyées au téléphone.
  static Future<void> _sendFavorites(WebSocket ws) async {
    try {
      final favs = await FavoritesRepository().getAllFavorites();
      ws.add(json.encode({
        'favorites': [
          for (final f in favs)
            {
              'id': f.id,
              'type': f.contentType.name,
              'name': f.name,
              'image': f.imagePath ?? '',
            },
        ],
      }));
    } catch (e) {
      ws.add(json.encode({'favorites': [], 'error': '$e'}));
    }
  }

  /// Lance un favori sur la télé (ferme le lecteur en cours si besoin).
  static Future<void> _play(Map<String, dynamic> m) async {
    try {
      final repo = FavoritesRepository();
      final favs = await repo.getAllFavorites();
      final fav = favs.where((f) => f.id == m['id']).firstOrNull;
      if (fav == null) return;
      // TV en direct ouverte : la chaîne y change directement.
      final live = LiveTvScreen.remotePlay;
      if (fav.contentType == model.ContentType.liveStream && live != null) {
        await live(fav.streamId);
        return;
      }
      final item = await repo.getContentItemFromFavorite(fav) ?? FavoritesSection.favoriteToContentItem(fav);
      final nav = appNavigatorKey.currentState;
      if (nav == null) return;
      if (TvPlayerKeys.isOpen) {
        nav.pop();
        await Future.delayed(const Duration(milliseconds: 400));
      }
      final ctx = appNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) navigateByContentType(ctx, item);
    } catch (e) {
      debugPrint('Télécommande (lecture) : $e');
    }
  }

  static void _move(TraversalDirection dir) {
    final node = FocusManager.instance.primaryFocus;
    final scope = node is FocusScopeNode ? node : null;
    if (node == null || (scope != null && scope.focusedChild == null)) {
      // Rien de sélectionné : on prend le premier élément de la page.
      final s = scope ?? FocusManager.instance.rootScope;
      final first = s.traversalDescendants.where((n) => n.canRequestFocus && !n.skipTraversal);
      if (first.isNotEmpty) {
        first.first.requestFocus();
        return;
      }
    }
    node?.focusInDirection(dir);
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx != null && !TvMode.isTv) {
      Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 200)).catchError((_) {});
    }
  }

  /// Texte tapé sur le téléphone, envoyé au champ sélectionné (recherche…).
  static void _text(String action, String? value) {
    final ctx = FocusManager.instance.primaryFocus?.context;
    final st = ctx?.findAncestorStateOfType<EditableTextState>();
    if (st == null) return;
    final cur = st.textEditingValue;
    switch (action) {
      case 'set':
        final v = value ?? '';
        st.userUpdateTextEditingValue(
          TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length)),
          SelectionChangedCause.keyboard,
        );
      case 'submit':
        st.performAction(TextInputAction.search);
      case 'clear':
        st.userUpdateTextEditingValue(TextEditingValue.empty, SelectionChangedCause.keyboard);
      default:
        st.userUpdateTextEditingValue(cur, SelectionChangedCause.keyboard);
    }
  }
}

class RemoteFavorite {
  final String id;
  final String type; // liveStream | vod | series
  final String name;
  final String image;
  const RemoteFavorite(this.id, this.type, this.name, this.image);
}

/// Une télé ou un PC trouvé sur le Wi-Fi.
class RemoteDevice {
  final String name;
  final String host;
  final int port;
  const RemoteDevice(this.name, this.host, this.port);
}

/// Côté téléphone : trouve les appareils et envoie les commandes.
class RemoteControlClient {
  RemoteControlClient._();

  static const _kLast = 'remote_last_v1';
  static WebSocket? _ws;
  static final ValueNotifier<RemoteDevice?> connected = ValueNotifier(null);

  /// Favoris reçus de la télé : (id, type, nom, image).
  static final ValueNotifier<List<RemoteFavorite>?> favorites = ValueNotifier(null);

  static void requestFavorites() => _send({'q': 'favorites'});

  static void play(RemoteFavorite f) {
    HapticFeedback.mediumImpact();
    _send({'play': {'id': f.id}});
  }

  static Future<List<RemoteDevice>> discover({Duration wait = const Duration(seconds: 2)}) async {
    final found = <String, RemoteDevice>{};
    RawDatagramSocket? s;
    try {
      s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      s.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final d = s?.receive();
        if (d == null) return;
        try {
          final j = json.decode(utf8.decode(d.data));
          if (j is Map && j['app'] == 'iptvplayer') {
            found[d.address.address] = RemoteDevice('${j['name']}', d.address.address, (j['port'] as num?)?.toInt() ?? _httpPort);
          }
        } catch (_) {}
      });
      final msg = utf8.encode(_discover);
      for (var i = 0; i < 3; i++) {
        s.send(msg, InternetAddress('255.255.255.255'), _udpPort);
        await Future.delayed(Duration(milliseconds: wait.inMilliseconds ~/ 3));
      }
    } catch (e) {
      debugPrint('Recherche télécommande : $e');
    } finally {
      s?.close();
    }
    return found.values.toList();
  }

  /// Dernier appareil et son code (reconnexion directe).
  static Future<(RemoteDevice, String)?> last() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kLast);
    if (raw == null) return null;
    try {
      final j = json.decode(raw) as Map;
      return (RemoteDevice('${j['name']}', '${j['host']}', (j['port'] as num).toInt()), '${j['code']}');
    } catch (_) {
      return null;
    }
  }

  /// null si connecté, sinon le message d'erreur.
  static Future<String?> connect(RemoteDevice d, String code) async {
    await disconnect();
    try {
      final ws = await WebSocket.connect('ws://${d.host}:${d.port}/ws?code=$code').timeout(const Duration(seconds: 5));
      _ws = ws;
      connected.value = d;
      ws.listen((msg) {
        try {
          final j = json.decode(msg as String);
          if (j is Map && j['favorites'] is List) {
            favorites.value = [
              for (final f in j['favorites'] as List)
                if (f is Map)
                  RemoteFavorite('${f['id']}', '${f['type']}', '${f['name']}', '${f['image'] ?? ''}'),
            ];
          }
        } catch (_) {}
      }, onDone: () {
        if (_ws == ws) {
          _ws = null;
          connected.value = null;
        }
      }, onError: (_) {});
      final p = await SharedPreferences.getInstance();
      await p.setString(_kLast, json.encode({'name': d.name, 'host': d.host, 'port': d.port, 'code': code}));
      return null;
    } on WebSocketException {
      return 'Code refusé. Vérifie le code affiché sur la télé (Réglages → Télécommande).';
    } catch (_) {
      return "Appareil introuvable. La télé doit être allumée, l'application ouverte, et sur le même Wi-Fi.";
    }
  }

  static Future<void> disconnect() async {
    final ws = _ws;
    _ws = null;
    connected.value = null;
    await ws?.close();
  }

  static void _send(Map<String, dynamic> m) {
    final ws = _ws;
    if (ws == null) return;
    try {
      ws.add(json.encode(m));
    } catch (_) {}
  }

  static void key(String k) {
    HapticFeedback.selectionClick();
    _send({'k': k});
  }

  static void player(String p) {
    HapticFeedback.selectionClick();
    _send({'p': p});
  }

  static void text(String action, [String? value]) => _send({'t': action, 'v': value});
}
