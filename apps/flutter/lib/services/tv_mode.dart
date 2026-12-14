import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mode télé : navigation à la télécommande (flèches + OK), contour visible
/// sur l'élément sélectionné, heure et météo dans le coin.
///
/// Détecté tout seul sur Android TV / Google TV / Fire TV ; peut être forcé
/// dans Réglages (« Mode TV : automatique / activé / désactivé »).
class TvMode {
  TvMode._();

  static const _kPref = 'tv_mode_v1'; // auto | on | off
  static final ValueNotifier<bool> enabled = ValueNotifier(false);
  static bool _detected = false;
  static String _choice = 'auto';

  static String get choice => _choice;
  static bool get isTv => enabled.value;

  /// Appareil reconnu comme une télé (quel que soit le réglage).
  static bool get detected => _detected;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _choice = p.getString(_kPref) ?? 'auto';
      if (!kIsWeb && Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        _detected = info.systemFeatures.contains('android.software.leanback') ||
            info.systemFeatures.contains('android.hardware.type.television');
      }
    } catch (e) {
      debugPrint('TvMode: $e');
    }
    _apply();
  }

  static Future<void> setChoice(String choice) async {
    _choice = choice;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kPref, choice);
    _apply();
  }

  static void _apply() {
    enabled.value = switch (_choice) {
      'on' => true,
      'off' => false,
      _ => _detected,
    };
  }
}
