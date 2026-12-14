import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class WeatherNow {
  final String city;
  final double temperature;
  final int code;
  final bool isDay;
  const WeatherNow(this.city, this.temperature, this.code, this.isDay);

  String get icon {
    final c = code;
    if (c == 0) return isDay ? '☀️' : '🌙';
    if (c <= 2) return isDay ? '🌤️' : '☁️';
    if (c == 3) return '☁️';
    if (c == 45 || c == 48) return '🌫️';
    if (c >= 51 && c <= 67) return '🌧️';
    if (c >= 71 && c <= 77) return '❄️';
    if (c >= 80 && c <= 82) return '🌦️';
    if (c >= 85 && c <= 86) return '🌨️';
    if (c >= 95) return '⛈️';
    return '🌡️';
  }

  String get label => '$icon ${temperature.round()}°';
}

class CityChoice {
  final String name;
  final double lat;
  final double lon;
  const CityChoice(this.name, this.lat, this.lon);
}

/// Météo du coin de l'écran : Open-Meteo (gratuit, sans clé). La ville est
/// trouvée d'après la connexion internet, ou choisie dans les réglages.
class WeatherService {
  WeatherService._();

  static const _kShow = 'corner_clock_weather_v1'; // auto | on | off
  static const _kCity = 'weather_city_v1';
  static final _client = http.Client();

  static final ValueNotifier<WeatherNow?> current = ValueNotifier(null);
  static final ValueNotifier<String> showChoice = ValueNotifier('auto');
  static DateTime? _fetchedAt;
  static CityChoice? _city;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    showChoice.value = p.getString(_kShow) ?? 'auto';
    final raw = p.getString(_kCity);
    if (raw != null) {
      try {
        final j = json.decode(raw) as Map;
        _city = CityChoice('${j['name']}', (j['lat'] as num).toDouble(), (j['lon'] as num).toDouble());
      } catch (_) {}
    }
  }

  static String? get cityName => _city?.name;

  static Future<void> setShow(String choice) async {
    showChoice.value = choice;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kShow, choice);
  }

  /// null = ville trouvée automatiquement.
  static Future<void> setCity(CityChoice? city) async {
    _city = city;
    final p = await SharedPreferences.getInstance();
    if (city == null) {
      await p.remove(_kCity);
    } else {
      await p.setString(_kCity, json.encode({'name': city.name, 'lat': city.lat, 'lon': city.lon}));
    }
    _fetchedAt = null;
    await refresh();
  }

  static Future<List<CityChoice>> searchCity(String query) async {
    if (query.trim().length < 2) return const [];
    try {
      final res = await _client
          .get(Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
            'name': query.trim(),
            'count': '8',
            'language': 'fr',
          }))
          .timeout(const Duration(seconds: 8));
      final data = json.decode(utf8.decode(res.bodyBytes));
      final list = data is Map ? data['results'] : null;
      if (list is! List) return const [];
      return [
        for (final r in list)
          if (r is Map && r['latitude'] is num)
            CityChoice(
              [r['name'], r['admin1'], r['country']].whereType<String>().toSet().join(', '),
              (r['latitude'] as num).toDouble(),
              (r['longitude'] as num).toDouble(),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<CityChoice?> _autoCity() async {
    try {
      final res = await _client.get(Uri.https('ipwho.is', '/')).timeout(const Duration(seconds: 8));
      final j = json.decode(utf8.decode(res.bodyBytes));
      if (j is Map && j['latitude'] is num) {
        return CityChoice('${j['city'] ?? ''}', (j['latitude'] as num).toDouble(), (j['longitude'] as num).toDouble());
      }
    } catch (_) {}
    return null;
  }

  /// Toutes les 30 minutes au plus.
  static Future<void> refresh() async {
    final at = _fetchedAt;
    if (at != null && DateTime.now().difference(at) < const Duration(minutes: 30)) return;
    _fetchedAt = DateTime.now();
    try {
      final city = _city ?? await _autoCity();
      if (city == null) return;
      final res = await _client
          .get(Uri.https('api.open-meteo.com', '/v1/forecast', {
            'latitude': '${city.lat}',
            'longitude': '${city.lon}',
            'current': 'temperature_2m,weather_code,is_day',
            'timezone': 'auto',
          }))
          .timeout(const Duration(seconds: 8));
      final j = json.decode(res.body);
      final c = j is Map ? j['current'] : null;
      if (c is Map && c['temperature_2m'] is num) {
        current.value = WeatherNow(
          city.name.split(',').first,
          (c['temperature_2m'] as num).toDouble(),
          (c['weather_code'] as num?)?.toInt() ?? 0,
          c['is_day'] != 0,
        );
      }
    } catch (e) {
      debugPrint('Météo : $e');
      _fetchedAt = DateTime.now().subtract(const Duration(minutes: 25)); // réessaie dans 5 min
    }
  }
}
