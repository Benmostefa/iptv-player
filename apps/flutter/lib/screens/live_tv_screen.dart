import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:ui';

import 'package:another_iptv_player/models/category.dart';
import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/repositories/favorites_repository.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/connection_guard.dart';
import 'package:another_iptv_player/services/event_bus.dart';
import 'package:another_iptv_player/services/live_grouping.dart';
import 'package:another_iptv_player/services/tv_data_service.dart';
import 'package:another_iptv_player/screens/live_guide_screen.dart';
import 'package:another_iptv_player/screens/matches_screen.dart';
import 'package:another_iptv_player/services/weather_service.dart';
import 'package:another_iptv_player/services/sync_service.dart';
import 'package:another_iptv_player/services/match_reminders.dart';
import 'package:another_iptv_player/services/remote_control.dart';
import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:http/http.dart' as http;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

enum _Panel { none, bouquets, channels }

/// Une entrée de la barre des bouquets.
class _Entry {
  final String id; // id du bouquet, 'fav', 'more' ou 'flags'
  final String name;
  final bool pinned;
  final IconData? icon;
  final String? country;
  const _Entry(this.id, this.name, {this.pinned = false, this.icon, this.country});
}

/// TV en direct façon télé : la dernière chaîne démarre en plein écran ;
/// OK ouvre la barre des bouquets (à gauche, transparente), puis les chaînes
/// du bouquet s'affichent sur une ligne en bas, sans cacher l'image.
class LiveTvScreen extends StatefulWidget {
  /// Dans la page « TV » (barre du haut visible), ou plein écran.
  final bool embedded;

  /// PC : passer tout de suite la fenêtre en plein écran.
  final bool startFullscreen;

  /// Page « TV » affichée (sinon la chaîne s'arrête).
  final bool active;
  const LiveTvScreen({super.key, this.embedded = false, this.startFullscreen = false, this.active = true});

  static final Set<_LiveTvScreenState> _states = {};

  /// TV en direct affichée à l'écran (onglet TV actif, rien par-dessus).
  static bool get isOpen => _states.any((s) => s._onScreen);

  /// Plein écran dans la page TV : la barre du haut de l'appli se cache
  /// (même lecteur, donc pas de deuxième connexion chez le fournisseur).
  static final ValueNotifier<bool> immersive = ValueNotifier(false);

  /// Favori « chaîne » lancé depuis le téléphone pendant que cet écran est ouvert.
  static Future<void> Function(String streamId)? remotePlay;

  static const _kLast = 'last_live_channel_v1';
  static const _kStart = 'tv_start_live_v1';

  /// Télé : démarrer sur la dernière chaîne (réglage, oui par défaut).
  static Future<bool> startOnLaunch() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kStart) ?? true;
  }

  static Future<void> setStartOnLaunch(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kStart, v);
  }
  static const _kPinned = 'pinned_bouquets_v2';
  static const _kHiddenCountries = 'hidden_countries_v1';
  static const _kQuality = 'live_quality_v1';
  static const _kQualityPerChannel = 'live_quality_per_channel_v1';

  @override
  State<LiveTvScreen> createState() => _LiveTvScreenState();
}

class _LiveTvScreenState extends State<LiveTvScreen> {
  late final Player _player = Player();
  late final VideoController _video = VideoController(_player);
  final _focus = FocusNode(debugLabel: 'live-tv');
  final _sideScroll = ScrollController();
  StreamSubscription? _remote;
  Timer? _clock;
  Timer? _bannerTimer;
  Timer? _panelTimer;

  List<LiveBouquet> _bouquets = const [];
  Set<String> _hiddenCountries = {};
  List<String> _countries = const [];
  int _flagIndex = 0;
  int _actionIndex = 0;

  /// Lignes fixes en haut de la barre (drapeaux, thèmes, raccourcis).
  static const _fixed = {'flags', 'themes', 'actions'};
  int get _headerCount => _entries.where((e) => _fixed.contains(e.id)).length;
  String? _themeFilter;
  int _themeIndex = 0;

  /// Thèmes des bouquets visibles (pour la ligne de sélection).
  List<(String, String, IconData)> get _themes {
    final seen = <String>{};
    final out = <(String, String, IconData)>[];
    for (final b in _bouquets) {
      if (_hiddenCountries.contains(b.country)) continue;
      final t = LiveGrouping.themeOf(b.name);
      if (seen.add(t.$1)) out.add(t);
    }
    return out;
  }

  /// Versions (qualités) de chaque chaîne, par id de la chaîne représentante.
  final Map<String, List<LiveVariant>> _variants = {};
  final Map<String, String> _repOf = {};
  String _qualityPref = '';

  /// Qualité choisie pour chaque chaîne : on ne la redemande plus.
  Map<String, String> _qualityByChannel = {};

  // Programme en cours / suivant de chaque carte de chaîne.
  final Map<String, (EpgProgram?, EpgProgram?)> _cardEpg = {};

  (EpgProgram?, EpgProgram?)? _epgFor(LiveStream l) {
    final c = _cardEpg[l.streamId];
    if (c != null) return c;
    _cardEpg[l.streamId] = (null, null);
    TvData.nowNext(l.streamId).then((r) {
      if (mounted) setState(() => _cardEpg[l.streamId] = r);
    });
    return null;
  }

  // Surveillance de la lecture : coupure internet, chaîne bloquée, serveur.
  Timer? _watchdog;
  Duration _lastPos = Duration.zero;
  DateTime _lastProgress = DateTime.now();
  bool _stalling = false;
  int _stallRetries = 0;
  String? _alert;
  IconData _alertIcon = Icons.info_outline;
  LiveStream? _fallbackFrom; // qualité d'origine pendant un passage en dessous
  Timer? _returnTimer;
  StreamSubscription? _netSub;

  /// Barre de la chaîne en cours (en bas) : logo, programme, qualités.
  bool _info = false;
  bool _infoFocus = false;
  int _infoQ = 0;
  Timer? _infoTimer;
  LiveStream? _qualityFor;
  int _qIndex = 0;

  // Matchs du jour, programme de la chaîne choisie dans la ligne.
  List<SportEvent> _sportEvents = const [];
  String? _selEpg;
  Timer? _selEpgTimer;
  String? _replayTitle;

  // Programme en cours / suivant (guide du fournisseur).
  String? _epgNow;
  String? _epgNext;
  Set<String> _pinned = {};
  bool _showAll = false;
  List<LiveStream> _favorites = const [];

  LiveStream? _playing;
  String? _playingBouquet;
  List<LiveStream> _playingList = const [];

  _Panel _panel = _Panel.none;
  int _side = 0;
  String? _stripBouquet;
  List<LiveStream> _strip = const [];
  int _stripIndex = 0;
  bool _loadingStrip = false;
  bool _banner = false;
  DateTime _now = DateTime.now();

  // PC : barre du haut (retour, plein écran) visible quand la souris bouge.
  static final bool _desktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  bool _mouseBar = false;
  bool _fullscreen = false;
  Timer? _mouseTimer;

  @override
  void initState() {
    super.initState();
    LiveTvScreen._states.add(this);
    RemoteControlServer.stateProviders.add(_remoteState);
    WakelockPlus.enable();
    _remote = EventBus().on<String>('remote_player').listen(_onRemote);
    LiveTvScreen.remotePlay = playFromRemote;
    GuideReminders.onWatch = (l) => playFromRemote(l.streamId);
    TvData.logosReady.addListener(_onLogos);
    WeatherService.current.addListener(_onLogos);
    SyncService.changed.addListener(_onSynced);
    MatchReminders.due.addListener(_onLogos);
    WeatherService.refresh();
    if (widget.startFullscreen && _desktop) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toggleFullscreen());
    }
    _clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    if (widget.active) _start();
  }

  bool _started = false;

  void _onLogos() {
    if (mounted) setState(() {});
  }

  /// Favoris reçus d'un autre appareil : chaînes et bouquets épinglés à jour.
  Future<void> _onSynced() async {
    await _loadFavorites();
    try {
      final prefs = await SharedPreferences.getInstance();
      _pinned = (prefs.getStringList(LiveTvScreen._kPinned) ?? const []).toSet();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      if (_stripBouquet == 'fav') _strip = _group(_favorites);
    });
  }

  void _start() {
    if (_started) {
      // Retour sur l'onglet : les bouquets s'ouvrent, la chaîne reprend.
      _openBouquets(autoClose: false);
      _resume();
      return;
    }
    _started = true;
    _init();
  }

  @override
  void didUpdateWidget(covariant LiveTvScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _start();
      _focus.requestFocus();
    } else if (!widget.active && old.active) {
      _player.stop();
      if (_fullscreen) _toggleFullscreen();
      if (mounted) setState(() => _panel = _Panel.none);
    }
  }

  @override
  void dispose() {
    LiveTvScreen._states.remove(this);
    RemoteControlServer.stateProviders.remove(_remoteState);
    _volTimer?.cancel();
    TvData.logosReady.removeListener(_onLogos);
    WeatherService.current.removeListener(_onLogos);
    SyncService.changed.removeListener(_onSynced);
    MatchReminders.due.removeListener(_onLogos);
    _selEpgTimer?.cancel();
    _infoTimer?.cancel();
    _watchdog?.cancel();
    _returnTimer?.cancel();
    _netSub?.cancel();
    if (LiveTvScreen.remotePlay == playFromRemote) LiveTvScreen.remotePlay = null;
    ConnectionGuard.lastPlaybackEnd = DateTime.now();
    WakelockPlus.disable();
    _remote?.cancel();
    _errSub?.cancel();
    _sizeSub?.cancel();
    _clock?.cancel();
    _bannerTimer?.cancel();
    _panelTimer?.cancel();
    _mouseTimer?.cancel();
    if (_fullscreen) defaultExitNativeFullscreen();
    if (widget.embedded) LiveTvScreen.immersive.value = false;
    _player.dispose();
    _focus.dispose();
    _sideScroll.dispose();
    super.dispose();
  }

  // ---- Données ---------------------------------------------------------------

  String? _error;
  String _status = 'Chargement des bouquets…';
  bool _hasPicture = false;
  StreamSubscription? _errSub;
  StreamSubscription? _sizeSub;
  int _attempt = 0;

  /// Adresses à essayer pour une chaîne : celle de l'appli, puis les formats
  /// Xtream habituels (certains fournisseurs n'acceptent que l'un d'eux).
  List<String> _urls(LiveStream l) {
    final p = AppState.currentPlaylist!;
    var base = (p.url ?? '').trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final auth = '${p.username}/${p.password}';
    return {
      _item(l).url,
      '$base/live/$auth/${l.streamId}.ts',
      '$base/live/$auth/${l.streamId}.m3u8',
    }.toList();
  }

  Future<void> _init() async {
    _errSub = _player.stream.error.listen((e) => _onPlayError('$e'));
    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) => _watch());
    _sizeSub = _player.stream.width.listen((w) {
      if ((w ?? 0) > 0 && !_hasPicture && mounted) setState(() => _hasPicture = true);
    });
    try {
      final repo = AppState.xtreamCodeRepository;
      if (repo == null) {
        setState(() => _error = 'Abonnement pas encore chargé. Reviens dans un instant.');
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      _pinned = (prefs.getStringList(LiveTvScreen._kPinned) ?? const []).toSet();
      _hiddenCountries = (prefs.getStringList(LiveTvScreen._kHiddenCountries) ?? const []).toSet();
      _qualityPref = prefs.getString(LiveTvScreen._kQuality) ?? '';
      try {
        _qualityByChannel = Map<String, String>.from(
            json.decode(prefs.getString(LiveTvScreen._kQualityPerChannel) ?? '{}') as Map);
      } catch (_) {}
      final cats = await repo.getLiveCategories().timeout(const Duration(seconds: 20)) ?? const <Category>[];
      _bouquets = LiveGrouping.bouquets(cats);
      final seen = <String>{};
      // Ordre : arabe, Algérie, puis les pays les plus fournis.
      final counts = <String, int>{};
      for (final b in _bouquets) {
        counts[b.country] = (counts[b.country] ?? 0) + 1;
      }
      int rank(String c) => c == 'AR' ? 0 : (c == 'DZ' ? 1 : 2);
      _countries = [for (final b in _bouquets) if (seen.add(b.country)) b.country]
        ..sort((a, b) {
          final r = rank(a).compareTo(rank(b));
          if (r != 0) return r;
          if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
          return (counts[b] ?? 0).compareTo(counts[a] ?? 0);
        });
      final order = {for (var i = 0; i < _countries.length; i++) _countries[i]: i};
      final indexed = [for (var i = 0; i < _bouquets.length; i++) (i, _bouquets[i])]
        ..sort((x, y) {
          final c = (order[x.$2.country] ?? 99).compareTo(order[y.$2.country] ?? 99);
          return c != 0 ? c : x.$1.compareTo(y.$1);
        });
      _bouquets = [for (final e in indexed) e.$2];
      if (!mounted) return;
      // Les bouquets s'affichent tout de suite ; la dernière chaîne se
      // charge derrière pendant qu'on navigue.
      _status = '';
      _openBouquets(autoClose: false);
      // Les favoris arrivent en arrière-plan (ne bloquent pas l'affichage).
      unawaited(_loadFavorites().then((_) {
        if (mounted) setState(() {});
      }));

      // Dernière chaîne regardée : elle démarre tout de suite.
      LiveStream? last;
      String? lastBouquet;
      try {
        final raw = prefs.getString(LiveTvScreen._kLast);
        if (raw != null) {
          final j = json.decode(raw) as Map;
          last = await repo.findLiveStreamById('${j['id']}').timeout(const Duration(seconds: 10));
          lastBouquet = j['bouquet'] as String?;
        }
      } catch (_) {}
      if (!mounted) return;
      if (last == null) {
        setState(() => _status = 'Choisis une chaîne dans les bouquets.');
        return;
      }
      final first = last;
      lastBouquet = _bouquetIdFor(lastBouquet ?? first.categoryId);
      final i = _entries.indexWhere((e) => e.id == lastBouquet);
      setState(() {
        _status = 'Lancement de « ${first.name} »…';
        if (i >= 0 && _panel == _Panel.bouquets) _side = i;
      });
      _scrollSide();
      if (!widget.embedded && !await ConnectionGuard.confirm(context)) {
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
      var bouquet = lastBouquet ?? _bouquetIdFor(last.categoryId);
      if (bouquet == 'fav') bouquet = _bouquetIdFor(last.categoryId); // les favoris peuvent ne pas être prêts
      final list = await _channelsOf(bouquet).timeout(const Duration(seconds: 15), onTimeout: () => [last!]);
      await _play(last, bouquet: bouquet, list: list.isEmpty ? [last] : list);
    } catch (e) {
      debugPrint('TV en direct : $e');
      if (!mounted) return;
      setState(() => _error = 'Impossible de charger les chaînes : $e');
      _openBouquets();
    }
  }

  /// Après le plein écran : reprendre la chaîne en cours ici.
  Future<void> _resume() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final j = json.decode(prefs.getString(LiveTvScreen._kLast) ?? '') as Map;
      final l = await AppState.xtreamCodeRepository?.findLiveStreamById('${j['id']}');
      if (l != null && mounted) {
        final b = _bouquetIdFor('${j['bouquet'] ?? l.categoryId}');
        await _play(l, bouquet: b, list: await _channelsOf(b));
      }
    } catch (_) {}
  }

  Future<void> _loadFavorites() async {
    try {
      final repo = AppState.xtreamCodeRepository!;
      final favs = await FavoritesRepository().getFavoritesByContentType(ContentType.liveStream);
      final out = <LiveStream>[];
      for (final f in favs) {
        final l = await repo.findLiveStreamById(f.streamId);
        if (l != null) out.add(l);
      }
      _favorites = out;
    } catch (_) {}
  }

  /// Bouquet (thème) contenant cette catégorie du fournisseur.
  String _bouquetIdFor(String id) {
    if (id == 'fav' || id.startsWith('fav:')) return id;
    for (final b in _bouquets) {
      if (b.id == id || b.categoryIds.contains(id)) return b.id;
    }
    return id;
  }

  /// Une seule tuile par chaîne ; ses qualités sont gardées à part.
  List<LiveStream> _group(List<LiveStream> all) {
    final out = <LiveStream>[];
    for (final (rep, variants) in LiveGrouping.channels(all)) {
      _variants[rep.streamId] = variants;
      for (final v in variants) {
        _repOf[v.stream.streamId] = rep.streamId;
      }
      out.add(rep);
    }
    return out;
  }

  Future<List<LiveStream>> _channelsOf(String bouquet) async {
    if (bouquet == 'fav') return _group(_favorites);
    if (bouquet.startsWith('fav:')) {
      final key = bouquet.substring(4);
      return _group(_favorites).where((l) => _themeOfStream(l).$1 == key).toList();
    }
    final repo = AppState.xtreamCodeRepository;
    if (repo == null) return const [];
    final b = _bouquets.where((x) => x.id == _bouquetIdFor(bouquet)).firstOrNull;
    final ids = b?.categoryIds ?? [bouquet];
    final lists = await Future.wait(ids.map((c) => repo.getLiveChannelsByCategoryId(categoryId: c)));
    return _group([for (final l in lists) ...?l]);
  }

  /// Version à jouer : la qualité choisie la dernière fois, sinon la meilleure.
  LiveStream _pick(LiveStream rep) {
    final v = _variants[_repOf[rep.streamId] ?? rep.streamId];
    if (v == null || v.isEmpty) return rep;
    // 1. qualité choisie pour cette chaîne, 2. dernière qualité choisie,
    // 3. la meilleure disponible (si la chaîne n'a pas la 4K, etc.).
    final own = _qualityByChannel[_channelKey(rep)];
    return (v.where((x) => x.quality == own).firstOrNull ??
            v.where((x) => x.quality == _qualityPref).firstOrNull ??
            v.first)
        .stream;
  }

  String _channelKey(LiveStream l) {
    final c = LiveGrouping.clean(l.name).toLowerCase();
    return c.isEmpty ? l.streamId : c;
  }

  /// Affiche la barre de la chaîne (elle se cache seule après un moment).
  void _showInfo({bool focus = false}) {
    final cur = _playing;
    if (cur == null) return;
    final v = _variantsOf(cur);
    _infoTimer?.cancel();
    final wasShown = _info;
    setState(() {
      _info = true;
      _infoFocus = focus;
      if (!wasShown) {
        _infoQ = v.indexWhere((x) => x.stream.streamId == cur.streamId).clamp(0, v.isEmpty ? 0 : v.length - 1);
      }
    });
    _infoTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && _panel == _Panel.none) setState(() => _info = _infoFocus = false);
    });
  }

  void _setAlert(String? text, [IconData icon = Icons.info_outline]) {
    if (!mounted) return;
    setState(() {
      _alert = text;
      _alertIcon = icon;
    });
  }

  /// Toutes les 2 s : l'image avance-t-elle encore ?
  void _watch() {
    final l = _playing;
    if (l == null || !_hasPicture || _replayTitle != null || !_player.state.playing) {
      _lastProgress = DateTime.now();
      return;
    }
    final pos = _player.state.position;
    if (pos != _lastPos) {
      _lastPos = pos;
      _lastProgress = DateTime.now();
      if (_alert != null && !_stalling && _fallbackFrom == null) _setAlert(null);
      _stallRetries = 0;
      return;
    }
    if (DateTime.now().difference(_lastProgress) > const Duration(seconds: 8)) {
      _onStall('image figée');
    }
  }

  Future<void> _onStall(String why) async {
    final l = _playing;
    if (l == null || _stalling || !mounted) return;
    _stalling = true;
    _lastProgress = DateTime.now();
    try {
      // 1. Internet coupé ?
      final net = await Connectivity().checkConnectivity();
      final online = net.any((c) => c != ConnectivityResult.none);
      if (!online) {
        _setAlert('Connexion internet perdue — la chaîne reprendra dès son retour', Icons.wifi_off);
        _netSub?.cancel();
        _netSub = Connectivity().onConnectivityChanged.listen((r) {
          if (r.any((c) => c != ConnectivityResult.none)) {
            _netSub?.cancel();
            _setAlert('Connexion revenue — reprise de la chaîne…', Icons.wifi);
            final cur = _playing;
            if (cur != null) _reopen(cur);
          }
        });
        return;
      }
      // 2. Qualité en dessous disponible : on y passe, retour plus tard.
      final v = _variantsOf(l);
      final i = v.indexWhere((x) => x.stream.streamId == l.streamId);
      if (i >= 0 && i + 1 < v.length) {
        final lower = v[i + 1];
        _fallbackFrom ??= l;
        _setAlert('La chaîne se bloque ($why) : passage en ${lower.quality.isEmpty ? 'qualité inférieure' : lower.quality}…',
            Icons.swap_vert);
        await _play(lower.stream, bouquet: _playingBouquet ?? 'fav', list: _playingList, exact: true);
        _returnTimer?.cancel();
        _returnTimer = Timer(const Duration(minutes: 3), _tryReturn);
        return;
      }
      // 3. Sinon : on relance la même chaîne, puis on prévient.
      _stallRetries++;
      if (_stallRetries <= 3) {
        _setAlert('Le serveur ne répond plus ($why) — nouvelle tentative $_stallRetries/3…', Icons.cloud_off);
        await _reopen(l);
      } else {
        _setAlert('Le serveur du fournisseur ne répond pas pour cette chaîne. Essaie-en une autre.', Icons.error_outline);
      }
    } finally {
      Future.delayed(const Duration(seconds: 6), () => _stalling = false);
    }
  }

  Future<void> _reopen(LiveStream l) async {
    _lastProgress = DateTime.now();
    try {
      await _player.open(Media(_urls(l)[_attempt.clamp(0, _urls(l).length - 1)]), play: true);
    } catch (_) {}
  }

  /// Après 3 min stables en qualité inférieure : on revient à la qualité choisie.
  Future<void> _tryReturn() async {
    final from = _fallbackFrom;
    if (from == null || !mounted) return;
    if (DateTime.now().difference(_lastProgress) > const Duration(seconds: 4)) {
      _returnTimer = Timer(const Duration(minutes: 2), _tryReturn);
      return;
    }
    _setAlert('Retour en ${LiveGrouping.qualityOf(from.name).isEmpty ? 'qualité normale' : LiveGrouping.qualityOf(from.name)}…',
        Icons.hd);
    _stalling = true;
    _fallbackFrom = null;
    await _play(from, bouquet: _playingBouquet ?? 'fav', list: _playingList, exact: true);
    _stalling = false;
    Future.delayed(const Duration(seconds: 5), () {
      if (_alert != null && _alert!.startsWith('Retour')) _setAlert(null);
    });
  }

  /// Changer la qualité depuis la barre de la chaîne.
  Future<void> _switchQuality(LiveVariant v) async {
    final cur = _playing;
    if (cur == null || v.stream.streamId == cur.streamId) return;
    await _rememberQuality(v, cur);
    await _play(v.stream, bouquet: _playingBouquet ?? 'fav', list: _playingList, exact: true);
    _showInfo(focus: _infoFocus);
  }

  Future<void> _rememberQuality(LiveVariant v, LiveStream channel) async {
    _qualityPref = v.quality;
    _qualityByChannel[_channelKey(channel)] = v.quality;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(LiveTvScreen._kQuality, v.quality);
    await prefs.setString(LiveTvScreen._kQualityPerChannel, json.encode(_qualityByChannel));
  }

  List<LiveVariant> _variantsOf(LiveStream l) => _variants[_repOf[l.streamId] ?? l.streamId] ?? const [];

  /// Tout cocher / tout décocher.
  Future<void> _toggleAllCountries() async {
    setState(() {
      if (_hiddenCountries.isEmpty) {
        _hiddenCountries = _countries.toSet();
      } else {
        _hiddenCountries.clear();
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(LiveTvScreen._kHiddenCountries, _hiddenCountries.toList());
  }

  void _selectTheme(int i) {
    final t = _themes;
    setState(() {
      _themeIndex = i;
      _themeFilter = i == 0 || i > t.length ? null : t[i - 1].$1;
    });
  }

  Future<void> _toggleCountry(String code) async {
    setState(() {
      if (!_hiddenCountries.remove(code)) _hiddenCountries.add(code);
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(LiveTvScreen._kHiddenCountries, _hiddenCountries.toList());
  }

  Future<void> _loadEpg(LiveStream l) async {
    _epgNow = null;
    _epgNext = null;
    try {
      final p = AppState.currentPlaylist!;
      var base = (p.url ?? '').trim();
      while (base.endsWith('/')) {
        base = base.substring(0, base.length - 1);
      }
      final uri = Uri.parse('$base/player_api.php').replace(queryParameters: {
        'username': p.username ?? '',
        'password': p.password ?? '',
        'action': 'get_short_epg',
        'stream_id': l.streamId,
        'limit': '2',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      final j = json.decode(utf8.decode(res.bodyBytes));
      final list = j is Map ? j['epg_listings'] : null;
      if (list is! List || list.isEmpty) return;
      String line(Map e) {
        String dec(String v) {
          try {
            return utf8.decode(base64.decode(v));
          } catch (_) {
            return v;
          }
        }
        final t = dec('${e['title'] ?? ''}');
        final start = '${e['start'] ?? ''}';
        final hh = start.length >= 16 ? start.substring(11, 16) : '';
        return hh.isEmpty ? t : '$hh  $t';
      }
      if (!mounted || _playing?.streamId != l.streamId) return;
      setState(() {
        _epgNow = line(list[0] as Map);
        if (list.length > 1) _epgNext = line(list[1] as Map);
      });
    } catch (_) {}
  }

  List<_Entry> get _entries {
    final visible = _bouquets
        .where((b) => !_hiddenCountries.contains(b.country))
        .where((b) => _themeFilter == null || LiveGrouping.themeOf(b.name).$1 == _themeFilter)
        .toList();
    final showRest = _showAll || _themeFilter != null;
    final pinned = visible.where((b) => _pinned.contains(b.id)).toList();
    final rest = visible.where((b) => !_pinned.contains(b.id)).toList();
    _Entry entry(LiveBouquet b, {bool pinned = false}) =>
        _Entry(b.id, b.name, pinned: pinned, icon: b.icon, country: b.country);
    return [
      if (_countries.length > 1) const _Entry('flags', 'Pays'),
      if (_themes.length > 1) const _Entry('themes', 'Thèmes'),
      // Favoris, programme, matchs : boutons fixes en haut.
      const _Entry('actions', 'Raccourcis'),
      // Favoris par thème (Sport, Cinéma, Info…).
      for (final t in _favThemes) _Entry('fav:${t.$1}', 'Favoris · ${t.$2} (${t.$4})', icon: t.$3),
      for (final b in pinned) entry(b, pinned: true),
      if (_themeFilter == null)
        _Entry('more', _showAll ? 'Masquer les autres bouquets' : 'Tous les bouquets (${rest.length})',
            icon: _showAll ? Icons.remove : Icons.add),
      if (showRest)
        for (final b in rest) entry(b),
    ];
  }

  /// Thème d'une chaîne : celui de son bouquet.
  (String, String, IconData) _themeOfStream(LiveStream l) {
    final b = _bouquets.where((x) => x.categoryIds.contains(l.categoryId)).firstOrNull;
    return LiveGrouping.themeOf(b?.name ?? l.name);
  }

  /// Thèmes présents dans les favoris : (clé, nom, icône, nombre).
  List<(String, String, IconData, int)> get _favThemes {
    if (_favorites.length < 2) return const [];
    final counts = <String, (String, String, IconData, int)>{};
    for (final f in _group(_favorites)) {
      final t = _themeOfStream(f);
      final c = counts[t.$1];
      counts[t.$1] = (t.$1, t.$2, t.$3, (c?.$4 ?? 0) + 1);
    }
    if (counts.length < 2) return const [];
    return counts.values.toList()..sort((a, b) => b.$4.compareTo(a.$4));
  }

  String _bouquetName(String? id) {
    if (id == 'fav') return 'Chaînes favorites';
    if (id == 'sport') return 'Matchs du jour';
    if (id != null && id.startsWith('fav:')) {
      final t = _favThemes.where((x) => 'fav:${x.$1}' == id).firstOrNull;
      return 'Favoris · ${t?.$2 ?? ''}';
    }
    final b = _bouquets.where((b) => b.id == id).firstOrNull;
    if (b == null) return '';
    return '${LiveGrouping.flagOf(b.country).$1}  ${b.name}';
  }

  // ---- Lecture ---------------------------------------------------------------

  ContentItem _item(LiveStream l) =>
      ContentItem(l.streamId, l.name, l.streamIcon, ContentType.liveStream, liveStream: l);

  Future<void> _play(LiveStream l, {required String bouquet, required List<LiveStream> list, bool exact = false}) async {
    if (!exact) l = _pick(l);
    _replayTitle = null;
    if (!_stalling) {
      _fallbackFrom = null;
      _returnTimer?.cancel();
      _alert = null;
      _stallRetries = 0;
    }
    _lastProgress = DateTime.now();
    unawaited(_loadEpg(l));
    setState(() {
      _playing = l;
      _playingBouquet = bouquet;
      _playingList = list;
    });
    _flashBanner();
    _attempt = 0;
    _hasPicture = false;
    _status = 'Lancement de « ${l.name} »…';
    await _openUrl(l);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(LiveTvScreen._kLast, json.encode({'id': l.streamId, 'bouquet': bouquet}));
  }

  Future<void> _openUrl(LiveStream l) async {
    final urls = _urls(l);
    final url = urls[_attempt.clamp(0, urls.length - 1)];
    try {
      await _player.open(Media(url), play: true);
    } catch (e) {
      _onPlayError('$e');
    }
    // Pas d'image après 12 s : on essaie l'adresse suivante.
    final attempt = _attempt;
    Future.delayed(const Duration(seconds: 12), () {
      if (!mounted || _hasPicture || _playing?.streamId != l.streamId || _attempt != attempt) return;
      _onPlayError('aucune image reçue');
    });
  }

  void _onPlayError(String e) {
    final l = _playing;
    if (l == null || !mounted) return;
    if (_hasPicture) {
      _onStall('erreur de lecture');
      return;
    }
    final urls = _urls(l);
    if (_attempt + 1 < urls.length) {
      _attempt++;
      setState(() => _status = 'Nouvel essai (${_attempt + 1}/${urls.length}) pour « ${l.name} »…');
      _openUrl(l);
    } else {
      setState(() => _status = 'La chaîne « ${l.name} » ne répond pas ($e).\nChoisis-en une autre avec OK / clic.');
    }
  }

  void _zap(int delta) {
    final list = _playingList;
    final cur = _playing;
    if (list.isEmpty || cur == null) return;
    final curRep = _repOf[cur.streamId] ?? cur.streamId;
    var i = list.indexWhere((x) => x.streamId == curRep);
    i = (i + delta) % list.length;
    if (i < 0) i += list.length;
    _play(list[i], bouquet: _playingBouquet ?? '', list: list);
  }

  void _flashBanner() {
    _bannerTimer?.cancel();
    setState(() => _banner = true);
    _bannerTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _banner = false);
    });
  }

  // ---- Panneaux --------------------------------------------------------------

  /// Les panneaux se ferment seuls après un moment sans touche.
  void _touch() {
    _panelTimer?.cancel();
    if (_panel == _Panel.none) return;
    _panelTimer = Timer(const Duration(seconds: 20), () {
      if (mounted && _playing != null) setState(() => _panel = _Panel.none);
    });
  }

  void _openBouquets({bool autoClose = true}) {
    final entries = _entries;
    var i = entries.indexWhere((e) => e.id == (_playingBouquet ?? 'fav'));
    if (i < 0) i = entries.indexWhere((e) => e.id == 'actions');
    if (i < 0) i = 0;
    setState(() {
      _panel = _Panel.bouquets;
      _side = i;
    });
    _scrollSide();
    if (autoClose) _touch();
  }

  void _scrollSide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_sideScroll.hasClients) return;
      final target = ((_side - _headerCount) * 52.0) - _sideScroll.position.viewportDimension / 2 + 26;
      _sideScroll.animateTo(
        target.clamp(0.0, _sideScroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _openStrip(String bouquet) async {
    if (bouquet == 'sport') {
      setState(() {
        _panel = _Panel.channels;
        _stripBouquet = 'sport';
        _loadingStrip = true;
        _strip = const [];
      });
      final ev = await TvData.sportToday();
      if (!mounted || _stripBouquet != 'sport') return;
      setState(() {
        _sportEvents = ev;
        _stripIndex = 0;
        _loadingStrip = false;
      });
      _touch();
      return;
    }
    setState(() {
      _panel = _Panel.channels;
      _stripBouquet = bouquet;
      _loadingStrip = true;
      _strip = const [];
    });
    final list = await _channelsOf(bouquet);
    if (!mounted || _stripBouquet != bouquet) return;
    final cur = _playing;
    final curRep = cur == null ? null : (_repOf[cur.streamId] ?? cur.streamId);
    var i = curRep == null ? 0 : list.indexWhere((x) => x.streamId == curRep);
    setState(() {
      _strip = list;
      _stripIndex = i < 0 ? 0 : i;
      _loadingStrip = false;
    });
    _selectionChanged();
    _touch();
  }

  /// Programme en cours de la chaîne choisie dans la ligne (un peu après).
  void _selectionChanged() {
    _selEpgTimer?.cancel();
    if (_stripBouquet == 'sport' || _strip.isEmpty) return;
    final l = _pick(_strip[_stripIndex.clamp(0, _strip.length - 1)]);
    setState(() => _selEpg = null);
    _selEpgTimer = Timer(const Duration(milliseconds: 450), () async {
      final (now, next) = await TvData.nowNext(l.streamId);
      if (!mounted || _strip.isEmpty || _pick(_strip[_stripIndex.clamp(0, _strip.length - 1)]).streamId != l.streamId) return;
      setState(() => _selEpg = now == null
          ? null
          : '${now.hours}  ${now.title}${next == null ? '' : '   ·   ensuite ${next.hours.split('–').first}  ${next.title}'}');
    });
  }

  /// Guide des programmes du bouquet affiché (ou de la chaîne en cours).
  Future<void> _openGuide() async {
    var id = _stripBouquet;
    if (id == null || id == 'sport') id = _playingBouquet ?? 'fav';
    final channels = await _channelsOf(id);
    if (!mounted) return;
    final choice = await Navigator.of(context).push<GuideChoice>(MaterialPageRoute(
      builder: (_) => LiveGuideScreen(title: _bouquetName(id), channels: [for (final c in channels) _pick(c)]),
    ));
    if (!mounted) return;
    _focus.requestFocus();
    if (choice == null) return;
    setState(() => _panel = _Panel.none);
    if (choice.replayUrl != null) {
      await _playReplay(choice.stream, choice.replayUrl!, choice.replayTitle ?? '');
    } else {
      await _play(choice.stream, bouquet: id, list: channels, exact: true);
    }
  }

  Future<void> _playReplay(LiveStream l, String url, String title) async {
    setState(() {
      _playing = l;
      _replayTitle = title;
      _hasPicture = false;
      _status = 'Replay : « $title »…';
    });
    _flashBanner();
    try {
      await _player.open(Media(url), play: true);
    } catch (e) {
      setState(() => _status = 'Replay indisponible ($e)');
    }
  }

  void _runAction(int i) {
    setState(() => _actionIndex = i);
    switch (i) {
      case 0:
        _openStrip('fav');
      case 1:
        _openGuide();
      default:
        _openMatches();
    }
  }

  /// Matchs du jour : écran avec équipes, heure et chaîne.
  Future<void> _openMatches() async {
    final sports = _bouquets
        .where((b) => !_hiddenCountries.contains(b.country) && LiveGrouping.themeOf(b.name).$1 == 'sport')
        .toList();
    final channels = <LiveStream>[];
    for (final b in sports.take(6)) {
      channels.addAll((await _channelsOf(b.id)).map(_pick));
      if (channels.length > 80) break;
    }
    if (!mounted) return;
    final chosen = await Navigator.of(context).push<Object>(
      MaterialPageRoute(builder: (_) => MatchesScreen(sportChannels: channels)),
    );
    if (!mounted) return;
    _focus.requestFocus();
    if (chosen == null) return;
    if (chosen is! LiveStream) {
      _openSportBouquet();
      return;
    }
    setState(() => _panel = _Panel.none);
    final b = _bouquetIdFor(chosen.categoryId);
    await _play(chosen, bouquet: b, list: await _channelsOf(b), exact: true);
  }

  /// Match choisi : ouvre le bouquet Sport (du même pays si possible).
  void _openSportBouquet() {
    final playingCountry = _bouquets.where((b) => b.id == _playingBouquet).firstOrNull?.country;
    final sports = _bouquets
        .where((b) => !_hiddenCountries.contains(b.country) && LiveGrouping.themeOf(b.name).$1 == 'sport')
        .toList()
      ..sort((a, b) => (a.country == playingCountry ? 0 : 1).compareTo(b.country == playingCountry ? 0 : 1));
    if (sports.isEmpty) return;
    _openStrip(sports.first.id);
  }

  Future<void> _togglePin(String id) async {
    if (id == 'fav' || id == 'more') return;
    setState(() {
      if (!_pinned.remove(id)) _pinned.add(id);
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(LiveTvScreen._kPinned, _pinned.toList());
    final i = _entries.indexWhere((e) => e.id == id);
    if (i >= 0) setState(() => _side = i);
    _scrollSide();
  }

  Future<void> _toggleFavorite(LiveStream l) async {
    final added = await FavoritesRepository().toggleFavorite(_item(l));
    await _loadFavorites();
    if (!mounted) return;
    setState(() {
      if (_stripBouquet == 'fav') _strip = _group(_favorites);
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 2),
      content: Text(added ? '« ${l.name} » ajoutée aux favoris' : '« ${l.name} » retirée des favoris'),
    ));
  }

  Future<void> _toggleFullscreen() async {
    // Même lecteur : on cache la barre du haut et on passe la fenêtre en
    // plein écran (un deuxième lecteur comptait comme un 2e écran).
    if (widget.embedded) LiveTvScreen.immersive.value = !_fullscreen;
    if (_desktop) {
      if (_fullscreen) {
        await defaultExitNativeFullscreen();
      } else {
        await defaultEnterNativeFullscreen();
      }
    }
    if (mounted) setState(() => _fullscreen = !_fullscreen);
  }

  void _onMouseMove() {
    if (!_desktop) return;
    _mouseTimer?.cancel();
    if (!_mouseBar) setState(() => _mouseBar = true);
    _mouseTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _mouseBar = false);
    });
  }

  // ---- Touches ---------------------------------------------------------------

  int _rowSize(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width - _sideWidth(context) - 72;
    return (w / 162).floor().clamp(3, 12);
  }

  double _sideWidth(BuildContext context) => (MediaQuery.sizeOf(context).width * 0.22).clamp(230.0, 340.0);

  static final _ok = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    return _handle(e.logicalKey) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  bool _handle(LogicalKeyboardKey k) {
    final back = k == LogicalKeyboardKey.goBack || k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.backspace;
    final menu = k == LogicalKeyboardKey.contextMenu;
    _touch();
    // Choix de la qualité ouvert : ◀ ▶ puis OK.
    final qFor = _qualityFor;
    if (qFor != null) {
      final v = _variantsOf(qFor);
      if (k == LogicalKeyboardKey.arrowLeft) {
        setState(() => _qIndex = (_qIndex - 1).clamp(0, v.length - 1));
      } else if (k == LogicalKeyboardKey.arrowRight) {
        setState(() => _qIndex = (_qIndex + 1).clamp(0, v.length - 1));
      } else if (_ok.contains(k)) {
        _chooseQuality(v[_qIndex]);
      } else if (back || k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
        setState(() => _qualityFor = null);
      }
      return true;
    }
    // Menu une 2e fois : referme ce qui est ouvert.
    if (menu && (_panel != _Panel.none || _info)) {
      setState(() {
        _panel = _Panel.none;
        _info = _infoFocus = false;
      });
      return true;
    }
    switch (_panel) {
      case _Panel.none:
        // Barre de la chaîne sélectionnée : ◀ ▶ qualité, OK applique.
        if (_info && _infoFocus) {
          final v = _variantsOf(_playing!);
          if ((k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) && v.length > 1) {
            setState(() => _infoQ = (_infoQ + (k == LogicalKeyboardKey.arrowRight ? 1 : -1)).clamp(0, v.length - 1));
            _showInfo(focus: true);
            return true;
          } else if (_ok.contains(k)) {
            if (v.length > 1 && _infoQ < v.length) _switchQuality(v[_infoQ]);
            return true;
          } else if (back || k == LogicalKeyboardKey.arrowDown) {
            setState(() => _info = _infoFocus = false);
            return true;
          } else if (k == LogicalKeyboardKey.arrowUp) {
            setState(() => _infoFocus = false);
            _openBouquets();
            return true;
          }
        }
        if (_ok.contains(k)) {
          // OK : la barre de la chaîne (qualité, programme) + les bouquets.
          if (_playing != null) {
            _showInfo(focus: true);
          } else {
            _openBouquets();
          }
        } else if (k == LogicalKeyboardKey.arrowLeft || menu) {
          _openBouquets();
        } else if (k == LogicalKeyboardKey.arrowRight) {
          _openStrip(_playingBouquet ?? 'fav');
        } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelUp) {
          _zap(1);
        } else if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.channelDown) {
          _zap(-1);
        } else if (k == LogicalKeyboardKey.mediaPlayPause || k == LogicalKeyboardKey.space) {
          _player.playOrPause();
        } else if (k == LogicalKeyboardKey.keyF) {
          _toggleFullscreen();
        } else if (k == LogicalKeyboardKey.escape && _fullscreen) {
          _toggleFullscreen();
        } else if ((k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.backspace) && !widget.embedded) {
          Navigator.of(context).maybePop();
        } else if (back) {
          return false; // laisse « Retour » fermer l'écran
        } else {
          return false;
        }
      case _Panel.bouquets:
        final entries = _entries;
        if (k == LogicalKeyboardKey.arrowUp) {
          setState(() => _side = (_side - 1).clamp(0, entries.length - 1));
          _scrollSide();
        } else if (k == LogicalKeyboardKey.arrowDown) {
          setState(() => _side = (_side + 1).clamp(0, entries.length - 1));
          _scrollSide();
        } else if (entries[_side].id == 'flags' &&
            (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) {
          setState(() => _flagIndex =
              (_flagIndex + (k == LogicalKeyboardKey.arrowRight ? 1 : -1)).clamp(0, _countries.length));
        } else if (entries[_side].id == 'actions' &&
            (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) {
          setState(() => _actionIndex = (_actionIndex + (k == LogicalKeyboardKey.arrowRight ? 1 : -1)).clamp(0, 2));
        } else if (entries[_side].id == 'themes' &&
            (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) {
          setState(() => _themeIndex =
              (_themeIndex + (k == LogicalKeyboardKey.arrowRight ? 1 : -1)).clamp(0, _themes.length));
        } else if (_ok.contains(k) || k == LogicalKeyboardKey.arrowRight) {
          final e = entries[_side];
          if (e.id == 'flags') {
            if (_flagIndex == 0) {
              _toggleAllCountries();
            } else {
              _toggleCountry(_countries[(_flagIndex - 1).clamp(0, _countries.length - 1)]);
            }
          } else if (e.id == 'themes') {
            _selectTheme(_themeIndex);
          } else if (e.id == 'actions') {
            _runAction(_actionIndex);
          } else if (e.id == 'guide') {
            _openGuide();
          } else if (e.id == 'sport') {
            _openMatches();
          } else if (e.id == 'more') {
            setState(() => _showAll = !_showAll);
            _scrollSide();
          } else {
            _openStrip(e.id);
          }
        } else if (menu) {
          _togglePin(entries[_side].id);
        } else if (back || k == LogicalKeyboardKey.arrowLeft) {
          setState(() => _panel = _Panel.none);
        } else {
          return false;
        }
      case _Panel.channels:
        final sport = _stripBouquet == 'sport';
        final n = sport ? _sportEvents.length : _strip.length;
        final before = _stripIndex;
        final row = _rowSize(context);
        if (k == LogicalKeyboardKey.arrowRight) {
          if (n > 0) setState(() => _stripIndex = (_stripIndex + 1).clamp(0, n - 1));
        } else if (k == LogicalKeyboardKey.arrowLeft) {
          if (_stripIndex % row == 0) {
            setState(() => _panel = _Panel.bouquets);
          } else {
            setState(() => _stripIndex--);
          }
        } else if (k == LogicalKeyboardKey.arrowDown) {
          if (n > 0 && _stripIndex + row < n) {
            setState(() => _stripIndex += row);
          } else if (n > 0 && (_stripIndex ~/ row) < ((n - 1) ~/ row)) {
            setState(() => _stripIndex = n - 1);
          }
        } else if (k == LogicalKeyboardKey.arrowUp) {
          if (_stripIndex >= row) {
            setState(() => _stripIndex -= row);
          } else {
            setState(() => _panel = _Panel.bouquets);
          }
        } else if (_ok.contains(k)) {
          if (n > 0) sport ? _openSportBouquet() : _openChannel(_strip[_stripIndex]);
        } else if (menu) {
          if (n > 0 && !sport) _toggleFavorite(_strip[_stripIndex]);
        } else if (back) {
          setState(() => _panel = _Panel.bouquets);
        } else {
          return false;
        }
        if (_stripIndex != before && _panel == _Panel.channels) _selectionChanged();
    }
    return true;
  }

  /// OK sur une chaîne : plusieurs qualités → on choisit, sinon on lance.
  void _openChannel(LiveStream rep) {
    final v = _variantsOf(rep);
    // Qualité déjà choisie pour cette chaîne : on lance directement.
    if (v.length > 1 && !_qualityByChannel.containsKey(_channelKey(rep))) {
      var i = v.indexWhere((x) => x.quality == _qualityPref);
      setState(() {
        _qualityFor = rep;
        _qIndex = i < 0 ? 0 : i;
      });
      return;
    }
    _play(rep, bouquet: _stripBouquet ?? 'fav', list: _strip);
    setState(() => _panel = _Panel.none);
  }

  Future<void> _chooseQuality(LiveVariant v) async {
    final channel = _qualityFor ?? v.stream;
    setState(() {
      _qualityFor = null;
      _panel = _Panel.none;
    });
    await _rememberQuality(v, channel);
    await _play(v.stream, bouquet: _stripBouquet ?? 'fav', list: _strip, exact: true);
  }

  /// Télécommande du téléphone.
  bool get _onScreen => mounted && widget.active && (ModalRoute.of(context)?.isCurrent ?? true);

  /// État envoyé à la télécommande du téléphone.
  Map<String, dynamic>? _remoteState() {
    if (!_onScreen) return null;
    final l = _playing;
    final vol = _player.state.volume.round();
    return {
      'player': true,
      'live': true,
      'playing': _player.state.playing,
      'volume': vol,
      'muted': vol == 0,
      'title': l == null ? '' : LiveGrouping.clean(l.name),
      'fav': l != null && _favorites.any((f) => _channelKey(f) == _channelKey(l)),
      'canFav': l != null,
    };
  }

  // ---- Volume (affiché à l'écran) ---------------------------------------------
  bool _volShow = false;
  Timer? _volTimer;
  double? _beforeMute;

  void _setVolume(double v) {
    v = v.clamp(0.0, 100.0);
    _player.setVolume(v);
    if (v > 0) _beforeMute = null;
    _flashVolume();
  }

  void _toggleMute() {
    final before = _beforeMute;
    if (before != null || _player.state.volume == 0) {
      _player.setVolume(before ?? 100);
      _beforeMute = null;
    } else {
      _beforeMute = _player.state.volume;
      _player.setVolume(0);
    }
    _flashVolume();
  }

  void _flashVolume() {
    _volTimer?.cancel();
    setState(() => _volShow = true);
    _volTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _volShow = false);
    });
  }

  Widget _buildVolume() {
    final v = _player.state.volume;
    final muted = v == 0;
    return Positioned(
      right: 32,
      top: 0,
      bottom: 0,
      child: Center(
        child: _glass(
          radius: 28,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(muted ? Icons.volume_off : (v < 50 ? Icons.volume_down : Icons.volume_up),
                    color: muted ? Colors.redAccent : Colors.white, size: 30),
                const SizedBox(height: 12),
                SizedBox(
                  width: 10,
                  height: 160,
                  child: RotatedBox(
                    quarterTurns: -1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: v / 100,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(muted ? 'Muet' : '${v.round()}',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onRemote(String cmd) {
    if (!_onScreen) return;
    const map = {
      'up': LogicalKeyboardKey.arrowUp,
      'down': LogicalKeyboardKey.arrowDown,
      'left': LogicalKeyboardKey.arrowLeft,
      'right': LogicalKeyboardKey.arrowRight,
      'ok': LogicalKeyboardKey.select,
      'menu': LogicalKeyboardKey.contextMenu,
    };
    final key = map[cmd];
    if (key != null) {
      _handle(key);
      return;
    }
    switch (cmd) {
      case 'back':
        if (_panel == _Panel.none) {
          Navigator.of(context).maybePop();
        } else {
          _handle(LogicalKeyboardKey.goBack);
        }
      case 'ch+':
      case 'next':
        _zap(1);
      case 'ch-':
      case 'previous':
        _zap(-1);
      case 'playpause':
        _player.playOrPause();
      case 'vol+':
        _setVolume(_player.state.volume + 10);
      case 'vol-':
        _setVolume(_player.state.volume - 10);
      case 'mute':
        _toggleMute();
      case 'fav':
        final l = _playing;
        if (l != null) _toggleFavorite(l);
    }
  }

  /// Favori lancé depuis le téléphone.
  Future<void> playFromRemote(String streamId) async {
    final l = await AppState.xtreamCodeRepository?.findLiveStreamById(streamId);
    if (l == null) return;
    await _loadFavorites();
    await _play(l, bouquet: 'fav', list: _group(_favorites), exact: true);
  }

  // ---- Affichage -------------------------------------------------------------

  Widget _glass({required Widget child, double radius = 20}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _sportTile(SportEvent e, int index, bool sel) {
    final t = e.time;
    final hh = t == null ? '' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final live = t != null && DateTime.now().isAfter(t) && DateTime.now().isBefore(t.add(const Duration(hours: 2)));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _stripIndex = index),
      child: GestureDetector(
        onTap: _openSportBouquet,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 176,
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: sel ? Colors.white.withValues(alpha: 0.92) : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(hh, style: TextStyle(color: sel ? Colors.black : Colors.white, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  if (live)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(6)),
                      child: const Text('EN COURS', style: TextStyle(color: Colors.white, fontSize: 9)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  e.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sel ? Colors.black : Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
              Text(
                e.league,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: sel ? Colors.black54 : Colors.white54, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _logo(String url, double size, [String name = '']) {
    // Pas de logo chez le fournisseur : celui d'iptv-org, s'il existe.
    if (url.isEmpty && name.isNotEmpty) url = TvData.logoFor(LiveGrouping.clean(name)) ?? '';
    if (url.isEmpty) return Icon(Icons.live_tv, color: Colors.white54, size: size * 0.6);
    return CachedNetworkImage(
      imageUrl: url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorWidget: (_, __, ___) => Icon(Icons.live_tv, color: Colors.white54, size: size * 0.6),
    );
  }

  static const _jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  static const _mois = [
    'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
    'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
  ];

  String get _time => '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
  String get _date => '${_jours[_now.weekday - 1]} ${_now.day} ${_mois[_now.month - 1]}';

  Widget _buildSide(BuildContext context, Size size) {
    final entries = _entries;
    final w = _sideWidth(context);
    final head = _headerCount;
    // Même bas que la ligne de chaînes (28 px du bord).
    return Positioned(
      left: 24,
      bottom: 28,
      width: w,
      height: size.height * 0.70,
      child: _glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lignes fixes : drapeaux, thèmes, raccourcis.
            const SizedBox(height: 6),
            for (var i = 0; i < head; i++)
              SizedBox(
                height: 52,
                child: switch (entries[i].id) {
                  'flags' => _flagsRow(_panel == _Panel.bouquets && i == _side),
                  'themes' => _themesRow(_panel == _Panel.bouquets && i == _side),
                  _ => _actionsRow(_panel == _Panel.bouquets && i == _side),
                },
              ),
            Divider(height: 10, color: Colors.white.withValues(alpha: 0.12)),
            Expanded(
              child: ListView.builder(
                controller: _sideScroll,
                padding: const EdgeInsets.symmetric(vertical: 2),
                itemExtent: 52,
                itemCount: entries.length - head,
                itemBuilder: (_, li) {
                  final i = li + head;
                  final e = entries[i];
                  final sel = _panel == _Panel.bouquets && i == _side;
                  if (e.id == 'flags') return _flagsRow(sel);
                  if (e.id == 'themes') return _themesRow(sel);
                  final playing = e.id == _playingBouquet;
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) {
                      if (_panel != _Panel.bouquets) return;
                      setState(() => _side = i);
                      _touch();
                    },
                    child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _side = i;
                        _panel = _Panel.bouquets;
                      });
                      _handle(LogicalKeyboardKey.select);
                    },
                    onSecondaryTap: () => _togglePin(e.id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: sel ? Colors.white : (e.id == _stripBouquet ? Colors.white12 : Colors.transparent),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          if (e.icon != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Icon(
                                e.icon,
                                size: 19,
                                color: sel ? Colors.black87 : (e.id == 'fav' ? Colors.amber : Colors.white70),
                              ),
                            ),
                          if (e.country != null && _countries.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _flag(e.country!, 20),
                            ),
                          Expanded(
                            child: Text(
                              e.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: sel ? Colors.black : (e.id == 'more' ? Colors.white60 : Colors.white),
                                fontSize: 15,
                                fontWeight: sel || playing ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (e.pinned) Icon(Icons.push_pin, size: 14, color: sel ? Colors.black54 : Colors.amber),
                          if (playing) Icon(Icons.graphic_eq, size: 16, color: sel ? Colors.black54 : Colors.redAccent),
                        ],
                      ),
                    ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Text(
                _desktop ? 'Clic droit : épingler le bouquet en haut' : 'Menu : épingler le bouquet en haut',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Drapeau d'un pays (image), ou un symbole pour arabe / autres.
  Widget _flag(String code, double h) {
    if (code == 'AR') {
      return Container(
        width: h * 1.4,
        height: h,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFF007A3D), borderRadius: BorderRadius.circular(3)),
        child: Text('ع', style: TextStyle(color: Colors.white, fontSize: h * 0.7, fontWeight: FontWeight.bold, height: 1)),
      );
    }
    final iso = code == 'UK' ? 'gb' : code.toLowerCase();
    if (code.length != 2 || code == 'AF') {
      return SizedBox(width: h * 1.4, height: h, child: Icon(Icons.public, size: h, color: Colors.white70));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: CachedNetworkImage(
        imageUrl: 'https://flagcdn.com/w80/$iso.png',
        width: h * 1.4,
        height: h,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => SizedBox(
          width: h * 1.4,
          height: h,
          child: Center(child: Text(code, style: TextStyle(color: Colors.white70, fontSize: h * 0.55))),
        ),
      ),
    );
  }

  Widget _chip({required bool focused, required bool on, required Widget child, required VoidCallback onTap, String? tip}) {
    final w = GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: focused ? Colors.white : Colors.white.withValues(alpha: on ? 0.14 : 0.03),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? Colors.white38 : Colors.transparent),
        ),
        child: Opacity(opacity: on || focused ? 1 : 0.35, child: child),
      ),
    );
    return tip == null ? w : Tooltip(message: tip, child: w);
  }

  /// Drapeaux : « Tout », puis arabe, Algérie et les autres pays.
  Widget _flagsRow(bool sel) {
    final allOn = _hiddenCountries.isEmpty;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: sel ? Colors.white12 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        itemCount: _countries.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, j) {
          final focused = sel && j == _flagIndex;
          if (j == 0) {
            return _chip(
              focused: focused,
              on: true,
              tip: allOn ? 'Tout décocher' : 'Tout cocher',
              onTap: () {
                setState(() => _flagIndex = 0);
                _toggleAllCountries();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(allOn ? Icons.check_box : Icons.check_box_outline_blank,
                      size: 16, color: focused ? Colors.black : Colors.white),
                  const SizedBox(width: 4),
                  Text('Tout', style: TextStyle(color: focused ? Colors.black : Colors.white, fontSize: 12)),
                ],
              ),
            );
          }
          final code = _countries[j - 1];
          final on = !_hiddenCountries.contains(code);
          return _chip(
            focused: focused,
            on: on,
            tip: '${LiveGrouping.flagOf(code).$2}${on ? '' : ' (caché)'}',
            onTap: () {
              setState(() => _flagIndex = j);
              _toggleCountry(code);
            },
            child: _flag(code, 18),
          );
        },
      ),
    );
  }

  /// Favoris, Programme, Matchs : trois gros boutons fixes.
  Widget _actionsRow(bool sel) {
    const items = [
      (Icons.star_rounded, 'Favoris', Colors.amber),
      (Icons.calendar_month, 'Programme', Color(0xFF7DD3FC)),
      (Icons.emoji_events, 'Matchs', Color(0xFFB9F35A)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          for (var j = 0; j < items.length; j++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: j < items.length - 1 ? 6 : 0),
                child: GestureDetector(
                  onTap: () => _runAction(j),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      decoration: BoxDecoration(
                        color: sel && j == _actionIndex
                            ? Colors.white
                            : (_stripBouquet == 'fav' && j == 0 ? Colors.white24 : Colors.white.withValues(alpha: 0.10)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(items[j].$1, size: 18, color: sel && j == _actionIndex ? Colors.black : items[j].$3),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              items[j].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: sel && j == _actionIndex ? Colors.black : Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Ligne de thèmes sous les drapeaux : Tous, Information, Sport…
  Widget _themesRow(bool sel) {
    final themes = _themes;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: sel ? Colors.white12 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        itemCount: themes.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, j) {
          final focused = sel && j == _themeIndex;
          final active = j == 0 ? _themeFilter == null : themes[j - 1].$1 == _themeFilter;
          final color = focused ? Colors.black : (active ? Colors.amber : Colors.white);
          return _chip(
            focused: focused,
            on: active || _themeFilter == null,
            onTap: () => _selectTheme(j),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(j == 0 ? Icons.apps : themes[j - 1].$3, size: 15, color: color),
                const SizedBox(width: 4),
                Text(j == 0 ? 'Tous' : themes[j - 1].$2, style: TextStyle(color: color, fontSize: 12)),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Barre de la chaîne en cours : logo, nom, programme, qualités.
  Widget _buildInfoBar(BuildContext context, Size size) {
    final l = _playing!;
    final v = _variantsOf(l);
    final left = _panel == _Panel.bouquets ? 24 + _sideWidth(context) + 16 : 24.0;
    final name = LiveGrouping.clean(l.name).isEmpty ? l.name : LiveGrouping.clean(l.name);
    final rep = _repOf[l.streamId] ?? l.streamId;
    final num = _playingList.indexWhere((x) => x.streamId == rep);
    final fav = _favorites.any((f) => (_repOf[f.streamId] ?? f.streamId) == rep);
    return Positioned(
      left: left,
      right: 24,
      bottom: 28,
      child: MouseRegion(
        onEnter: (_) => _infoTimer?.cancel(),
        child: _glass(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Row(
              children: [
                Container(
                  width: 96,
                  height: 72,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                  child: _logo(l.streamIcon, 64, l.name),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (num >= 0)
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Text('${num + 1}', style: const TextStyle(color: Colors.white54, fontSize: 20)),
                            ),
                          Flexible(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (fav) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.star, color: Colors.amber, size: 20)),
                          const SizedBox(width: 12),
                          Text(_time, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _replayTitle != null
                            ? 'Replay : $_replayTitle'
                            : (_epgNow == null ? _bouquetName(_playingBouquet) : 'En ce moment : $_epgNow'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      if (_epgNext != null && _replayTitle == null)
                        Text(
                          'Ensuite : $_epgNext',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                // Qualités : la version en cours est en blanc.
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      v.length > 1 ? 'Qualité' : 'Qualité unique',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var j = 0; j < v.length; j++)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: GestureDetector(
                              onTap: () {
                                setState(() => _infoQ = j);
                                _switchQuality(v[j]);
                              },
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 120),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: v[j].stream.streamId == l.streamId
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: _infoFocus && j == _infoQ ? Colors.amber : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: Text(
                                    v[j].quality.isEmpty ? 'Standard' : v[j].quality,
                                    style: TextStyle(
                                      color: v[j].stream.streamId == l.streamId ? Colors.black : Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Choix de la qualité au-dessus des chaînes.
  Widget _buildQualityPicker(BuildContext context) {
    final rep = _qualityFor!;
    final v = _variantsOf(rep);
    return Positioned(
      left: 24 + _sideWidth(context) + 16,
      bottom: 28 + 256 + 12,
      child: _glass(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Qualité pour « ${LiveGrouping.clean(rep.name)} »',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var j = 0; j < v.length; j++)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => _chooseQuality(v[j]),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) => setState(() => _qIndex = j),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: j == _qIndex ? Colors.white : Colors.white12,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              v[j].quality.isEmpty ? 'Standard' : v[j].quality,
                              style: TextStyle(
                                color: j == _qIndex ? Colors.black : Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStrip(BuildContext context, Size size) {
    final left = 24 + _sideWidth(context) + 16;
    final row = _rowSize(context);
    final sport = _stripBouquet == 'sport';
    final n = sport ? _sportEvents.length : _strip.length;
    final rowIndex = n == 0 ? 0 : _stripIndex ~/ row;
    final rows = n == 0 ? 0 : (n - 1) ~/ row + 1;
    final start = rowIndex * row;
    final items = sport ? const <LiveStream>[] : _strip.skip(start).take(row).toList();
    final events = sport ? _sportEvents.skip(start).take(row).toList() : const <SportEvent>[];
    return Positioned(
      left: left,
      right: 24,
      bottom: 28,
      height: 256,
      // PC : la molette passe d'une ligne de chaînes à l'autre.
      child: Listener(
        onPointerSignal: (ev) {
          if (ev is PointerScrollEvent) {
            _handle(ev.scrollDelta.dy > 0 ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowUp);
            if (_panel != _Panel.channels) setState(() => _panel = _Panel.channels);
          }
        },
      child: _glass(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _bouquetName(_stripBouquet),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (rows > 1) ...[
                    Text('Ligne ${rowIndex + 1} / $rows', style: const TextStyle(color: Colors.white60)),
                    if (_desktop) ...[
                      IconButton(
                        tooltip: 'Ligne précédente',
                        visualDensity: VisualDensity.compact,
                        onPressed: rowIndex > 0 ? () => setState(() => _stripIndex -= row) : null,
                        icon: const Icon(Icons.keyboard_arrow_up, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: 'Ligne suivante',
                        visualDensity: VisualDensity.compact,
                        onPressed: rowIndex < rows - 1
                            ? () => setState(() => _stripIndex = (_stripIndex + row).clamp(0, n - 1))
                            : null,
                        icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white),
                      ),
                    ] else
                      const Text('  ·  ▼ suite', style: TextStyle(color: Colors.white60)),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loadingStrip
                    ? const Center(child: CircularProgressIndicator())
                    : n == 0
                        ? Center(
                            child: Text(
                              sport
                                  ? 'Aucun match trouvé aujourd\'hui.'
                                  : 'Aucune chaîne ici.\nMenu sur une chaîne : l\'ajouter aux favoris.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white60),
                            ),
                          )
                        : Row(
                            children: [
                              if (sport)
                                for (var j = 0; j < events.length; j++)
                                  _sportTile(events[j], start + j, start + j == _stripIndex)
                              else
                                for (var j = 0; j < items.length; j++)
                                  _channelTile(items[j], start + j, start + j == _stripIndex),
                            ],
                          ),
              ),
              if (!sport && _selEpg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '▶ $_selEpg',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              Text(
                sport
                    ? 'OK / clic : ouvrir les chaînes Sport  ·  données TheSportsDB'
                    : _desktop
                    ? 'Clic : regarder  ·  clic droit : favori  ·  molette : autres chaînes'
                    : 'OK : regarder  ·  Menu : favori  ·  Retour : bouquets',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 11),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// PC : retour, nom de la chaîne, bouquets, plein écran.
  Widget _buildMouseBar() {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: AnimatedOpacity(
        opacity: _mouseBar || _playing == null ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black87, Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              if (!widget.embedded)
                IconButton(
                  tooltip: 'Retour (Échap)',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _playing?.name ?? 'TV en direct',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                onPressed: () => _panel == _Panel.none ? _openBouquets() : setState(() => _panel = _Panel.none),
                icon: const Icon(Icons.view_list, color: Colors.white),
                label: const Text('Bouquets', style: TextStyle(color: Colors.white)),
              ),
              IconButton(
                tooltip: 'Plein écran (F)',
                onPressed: _toggleFullscreen,
                icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tuile de chaîne : le logo en grand, le nom en petit (le reste
  /// s'affiche dans la barre de la chaîne quand on la choisit).
  Widget _channelTile(LiveStream l, int index, bool sel) {
    final cur = _playing;
    final playing = cur != null && (_repOf[cur.streamId] ?? cur.streamId) == l.streamId;
    final fav = _favorites.any((f) => (_repOf[f.streamId] ?? f.streamId) == l.streamId);
    final epg = _epgFor(_pick(l));
    final now = epg?.$1;
    final progress = now == null
        ? null
        : (DateTime.now().difference(now.start).inSeconds / now.end.difference(now.start).inSeconds).clamp(0.0, 1.0);
    final name = LiveGrouping.clean(l.name).isEmpty ? l.name : LiveGrouping.clean(l.name);
    const blue = Color(0xFF2F6FE4);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _stripIndex = index);
        _selectionChanged();
        _touch();
      },
      child: GestureDetector(
        onTap: () {
          setState(() {
            _stripIndex = index;
            _panel = _Panel.channels;
          });
          _handle(LogicalKeyboardKey.select);
        },
        onSecondaryTap: () => _toggleFavorite(l),
        child: AnimatedScale(
          scale: sel ? 1.06 : 1,
          duration: const Duration(milliseconds: 140),
          child: Container(
            width: 150,
            margin: const EdgeInsets.only(right: 12),
            child: Column(
              children: [
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: sel ? Colors.white : const Color(0xFF1C2333).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: playing ? Colors.pinkAccent : (sel ? blue : Colors.white.withValues(alpha: 0.06)),
                        width: playing || sel ? 3 : 1,
                      ),
                      boxShadow: sel ? [BoxShadow(color: blue.withValues(alpha: 0.5), blurRadius: 18)] : null,
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(child: Center(child: _logo(l.streamIcon, 96, l.name))),
                        if (fav) const Positioned(top: 0, right: 0, child: Icon(Icons.star, size: 16, color: Colors.amber)),
                        if (progress != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 3,
                                backgroundColor: sel ? Colors.black12 : Colors.white12,
                                color: Colors.pinkAccent,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: sel ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// En haut, au centre : ce qui passe sur la chaîne en cours.
  Widget _buildNowPlaying(Size size) {
    final l = _playing;
    if (l == null) return const SizedBox.shrink();
    final name = LiveGrouping.clean(l.name).isEmpty ? l.name : LiveGrouping.clean(l.name);
    return Positioned(
      top: 22,
      left: size.width * 0.28,
      right: size.width * 0.28,
      child: IgnorePointer(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFFE0245E), borderRadius: BorderRadius.circular(20)),
                  child: Text(_replayTitle != null ? 'REPLAY' : 'EN DIRECT',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600,
                          shadows: [Shadow(blurRadius: 8)])),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _replayTitle ?? (_epgNow?.replaceFirst(RegExp(r'^\d\d:\d\d\s+'), '') ?? ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800,
                  shadows: [Shadow(blurRadius: 14)]),
            ),
            Text(
              _bouquetName(_playingBouquet).toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1, shadows: [Shadow(blurRadius: 8)]),
            ),
          ],
        ),
      ),
    );
  }

  /// Heure et météo en grand, en haut à droite (comme sur une box TV).
  Widget _buildClock() {
    final w = WeatherService.current.value;
    return Positioned(
      top: 18,
      right: 28,
      child: IgnorePointer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (w != null)
              Text('${w.icon}  ${w.temperature.round()}°C',
                  style: const TextStyle(color: Colors.white, fontSize: 20, shadows: [Shadow(blurRadius: 10)])),
            Text(_time,
                style: const TextStyle(
                    color: Colors.white, fontSize: 56, fontWeight: FontWeight.w300, height: 1.05,
                    shadows: [Shadow(blurRadius: 14)])),
            Text(_date,
                style: const TextStyle(color: Colors.white70, fontSize: 15, shadows: [Shadow(blurRadius: 10)])),
          ],
        ),
      ),
    );
  }

  Widget _buildBanner(Size size) {
    final l = _playing;
    if (l == null) return const SizedBox.shrink();
    final rep = _repOf[l.streamId] ?? l.streamId;
    final i = _playingList.indexWhere((x) => x.streamId == rep);
    final vol = _player.state.volume;
    final q = LiveGrouping.qualityOf(l.name);
    return Positioned(
      left: 32,
      bottom: 32,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size.width * 0.6),
        child: AnimatedOpacity(
        opacity: _banner && _panel == _Panel.none ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: _glass(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 22, 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 64, height: 64, child: _logo(l.streamIcon, 64, l.name)),
                const SizedBox(width: 16),
                Flexible(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${i >= 0 ? '${i + 1}  ' : ''}${LiveGrouping.clean(l.name).isEmpty ? l.name : LiveGrouping.clean(l.name)}'
                      '${q.isEmpty ? '' : '  ·  $q'}',
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    if (_replayTitle != null)
                      Text('Replay : $_replayTitle', style: const TextStyle(color: Colors.amberAccent)),
                    if (_epgNow != null && _replayTitle == null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'En ce moment : $_epgNow',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      if (_epgNext != null)
                        Text(
                          'Ensuite : $_epgNext',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      '${_bouquetName(_playingBouquet)}  ·  $_time${vol < 100 ? '  ·  ${vol <= 0 ? '🔇' : '🔊 ${vol.round()} %'}' : ''}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'OK : bouquets  ·  ▲ ▼ : chaîne suivante',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 11),
                    ),
                  ],
                ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return PopScope(
      // Retour ferme d'abord les panneaux, puis l'écran.
      canPop: widget.embedded || _panel == _Panel.none,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !widget.embedded) _handle(LogicalKeyboardKey.goBack);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _focus,
          autofocus: widget.active,
          canRequestFocus: widget.active,
          onKeyEvent: _onKey,
          child: MouseRegion(
            onHover: (_) => _onMouseMove(),
            child: GestureDetector(
            // Téléphone / PC : toucher l'image ouvre les bouquets,
            // double-clic = plein écran.
            onTap: () {
              if (_panel == _Panel.none) {
                _showInfo();
                _openBouquets();
              } else {
                setState(() {
                  _panel = _Panel.none;
                  _info = _infoFocus = false;
                });
              }
            },
            onDoubleTap: _desktop ? _toggleFullscreen : null,
            // Toute la place disponible : sans « expand », la pile pouvait
            // prendre une taille nulle et tout disparaissait (écran noir).
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(child: Video(controller: _video, controls: NoVideoControls)),
                if (_error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                    ),
                  )
                else if (!_hasPicture && _panel != _Panel.none && _status.isNotEmpty)
                  Positioned(
                    right: 32,
                    top: 24,
                    child: _glass(
                      radius: 14,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!_status.contains('ne répond pas') && !_status.startsWith('Choisis'))
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            const SizedBox(width: 10),
                            Text(_status, style: const TextStyle(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (!_hasPicture && _panel == _Panel.none)
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_status.contains('ne répond pas') && !_status.startsWith('Choisis'))
                          const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(_status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                _buildBanner(size),
                if (_panel != _Panel.none || _info) ...[
                  // Voile sombre pour bien lire les menus.
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x99000000), Color(0x22000000), Color(0xAA000000)],
                            stops: [0, 0.45, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildNowPlaying(size),
                  // Rappel de match : il prend la place de l'heure.
                  if (MatchReminders.due.value == null) _buildClock(),
                ],
                if (_panel != _Panel.none) _buildSide(context, size),
                if (_panel == _Panel.channels) _buildStrip(context, size),
                if (_panel == _Panel.channels && _qualityFor != null) _buildQualityPicker(context),
                if (_info && _panel != _Panel.channels && _playing != null) _buildInfoBar(context, size),
                if (_desktop) _buildMouseBar(),
                if (_volShow) _buildVolume(),
                if (_alert != null)
                  Positioned(
                    top: 64,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _glass(
                        radius: 16,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_alertIcon, color: Colors.amberAccent),
                              const SizedBox(width: 10),
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: size.width * 0.6),
                                child: Text(_alert!, style: const TextStyle(color: Colors.white, fontSize: 15)),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _setAlert(null),
                                icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Téléphone : la même interface que sur la télé et le PC, en plein écran
/// paysage. L'écran étant petit, tout est dessiné comme sur un écran de
/// 600 points de haut puis réduit, pour garder les mêmes proportions.
class PhoneTvPage extends StatefulWidget {
  const PhoneTvPage({super.key});

  static bool get isPhone => (Platform.isAndroid || Platform.isIOS) && !TvMode.isTv;

  @override
  State<PhoneTvPage> createState() => _PhoneTvPageState();
}

class _PhoneTvPageState extends State<PhoneTvPage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final real = mq.size;
    const target = 600.0;
    // Même arbre dans tous les cas (sinon la chaîne redémarrerait quand le
    // téléphone pivote).
    final k = real.height > 0 && real.height < target ? target / real.height : 1.0;
    final virt = Size(real.width * k, real.height * k);
    return ColoredBox(
      color: Colors.black,
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: virt.width,
          height: virt.height,
          child: MediaQuery(
            data: mq.copyWith(
              size: virt,
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
              viewInsets: EdgeInsets.zero,
            ),
            child: const LiveTvScreen(),
          ),
        ),
      ),
    );
  }
}
