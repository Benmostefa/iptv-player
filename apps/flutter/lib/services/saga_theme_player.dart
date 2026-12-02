import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Musique de fond des sagas : extrait du thème principal (aperçu iTunes
/// de 30 s, joué en boucle, volume bas).
class SagaThemePlayer {
  SagaThemePlayer._();

  /// Recherche iTunes du générique de chaque saga ("nom|tv" pour les séries).
  static const Map<String, String> _queries = {
    'Star Wars': 'John Williams Star Wars Main Title',
    'Marvel': 'Alan Silvestri The Avengers',
    'Harry Potter': "John Williams Hedwig's Theme",
    'X-Men': 'Ron Wasserman X-Men Theme',
    'DC Univers': 'Hans Zimmer Junkie XL Is She With You',
    'La Terre du Milieu': 'Howard Shore Concerning Hobbits',
    'James Bond': 'James Bond Theme Monty Norman',
    'Fast & Furious': 'Wiz Khalifa See You Again',
    'Mission: Impossible': 'Lalo Schifrin Mission Impossible Theme',
    'Jurassic Park': 'John Williams Theme From Jurassic Park',
    'Pirates des Caraïbes': "Klaus Badelt He's a Pirate",
    'Matrix': 'Rob Dougan Clubbed to Death',
    'John Wick': 'Le Castle Vania LED Spirals',
    'Indiana Jones': 'John Williams Raiders March',
    'Retour vers le futur': 'Alan Silvestri Back to the Future',
    'Dune': "Hans Zimmer Paul's Dream",
    'Avatar': "James Horner Jake's First Flight",
    'Hunger Games': 'James Newton Howard The Hanging Tree',
    'Twilight': "Carter Burwell Bella's Lullaby",
    'Transformers': 'Steve Jablonsky Arrival to Earth',
    'Rocky / Creed': 'Bill Conti Gonna Fly Now',
    'Alien': 'Jerry Goldsmith Alien Main Title',
    'Terminator': 'Brad Fiedel The Terminator Theme',
    'Toy Story': "Randy Newman You've Got a Friend in Me",
    'Shrek': 'Smash Mouth All Star',
    'Moi, moche et méchant': 'Pharrell Williams Happy',
    "L'Âge de glace": 'John Powell Ice Age',
    'Game of Thrones|tv': 'Ramin Djawadi Game of Thrones Main Title',
    'Star Wars|tv': 'Ludwig Goransson The Mandalorian',
    'Marvel|tv': 'Natalie Holt Loki Green Theme',
    'The Walking Dead|tv': 'Bear McCreary The Walking Dead Main Title',
    'Breaking Bad|tv': 'Dave Porter Breaking Bad Main Title',
    'The Boys|tv': 'Christopher Lennertz The Boys',
    'DC|tv': 'Wig Wam Do Ya Wanna Taste It',
    'Le Seigneur des anneaux|tv': 'Bear McCreary The Rings of Power Main Title',
    'Yellowstone|tv': 'Brian Tyler Yellowstone Theme',
  };

  static const _mutedPref = 'saga_theme_muted';
  static const _cachePref = 'saga_theme_urls_v1';
  static bool? _muted;
  static Map<String, String>? _urls;
  static Player? _player;
  static String? _current;

  static Future<bool> isMuted() async {
    if (_muted != null) return _muted!;
    final prefs = await SharedPreferences.getInstance();
    return _muted = prefs.getBool(_mutedPref) ?? false;
  }

  static Future<void> setMuted(bool v) async {
    _muted = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_mutedPref, v);
    await _player?.setVolume(v ? 0 : 30);
  }

  static String _key(String name, bool isTv) => isTv ? '$name|tv' : name;

  static Future<String?> _previewUrl(String name, bool isTv) async {
    final prefs = await SharedPreferences.getInstance();
    _urls ??= Map<String, String>.from(
      (json.decode(prefs.getString(_cachePref) ?? '{}') as Map).cast<String, String>(),
    );
    final key = _key(name, isTv);
    final cached = _urls![key];
    if (cached != null) return cached.isEmpty ? null : cached;
    final term = _queries[key] ?? _queries[name] ?? '$name theme soundtrack';
    try {
      final uri = Uri.https('itunes.apple.com', '/search', {
        'term': term,
        'entity': 'song',
        'limit': '3',
        'country': 'FR',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final data = json.decode(utf8.decode(res.bodyBytes));
      final results = data is Map ? data['results'] : null;
      String? url;
      if (results is List) {
        for (final r in results) {
          if (r is Map && r['previewUrl'] is String) {
            url = r['previewUrl'] as String;
            break;
          }
        }
      }
      _urls![key] = url ?? '';
      await prefs.setString(_cachePref, json.encode(_urls));
      return url;
    } catch (_) {
      return null;
    }
  }

  /// Lance le thème de la saga (sauf si le son est coupé).
  static Future<void> play(String name, bool isTv) async {
    final key = _key(name, isTv);
    _current = key;
    final url = await _previewUrl(name, isTv);
    if (url == null || _current != key) return;
    try {
      final p = _player ??= Player();
      await p.setVolume(await isMuted() ? 0 : 30);
      await p.setPlaylistMode(PlaylistMode.single);
      await p.open(Media(url), play: true);
    } catch (_) {}
  }

  static Future<void> pause() async {
    try {
      await _player?.pause();
    } catch (_) {}
  }

  static Future<void> resume() async {
    if (_current == null) return;
    try {
      await _player?.play();
    } catch (_) {}
  }

  /// Arrête la musique (en quittant la page de la saga).
  static Future<void> stop(String name, bool isTv) async {
    if (_current != _key(name, isTv)) return;
    _current = null;
    try {
      await _player?.stop();
    } catch (_) {}
  }
}
