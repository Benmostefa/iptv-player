import 'dart:async';

import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:another_iptv_player/services/weather_service.dart';
import 'package:flutter/material.dart';

/// Heure et météo, affichées dans la barre du haut (sur la télé par défaut,
/// ou partout si activé dans les réglages).
class ClockWeather extends StatefulWidget {
  const ClockWeather({super.key});

  @override
  State<ClockWeather> createState() => _ClockWeatherState();
}

class _ClockWeatherState extends State<ClockWeather> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WeatherService.refresh();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      final now = DateTime.now();
      if (now.minute != _now.minute) {
        setState(() => _now = now);
        WeatherService.refresh();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static bool visible() => switch (WeatherService.showChoice.value) {
        'on' => true,
        'off' => false,
        _ => TvMode.isTv,
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([WeatherService.showChoice, TvMode.enabled, WeatherService.current]),
      builder: (context, _) {
        if (!visible()) return const SizedBox.shrink();
        final w = WeatherService.current.value;
        final time = '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (w != null) ...[
                Tooltip(
                  message: w.city,
                  child: Text(w.label, style: const TextStyle(fontSize: 16, color: Colors.white)),
                ),
                const SizedBox(width: 12),
              ],
              Text(
                time,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ],
          ),
        );
      },
    );
  }
}
