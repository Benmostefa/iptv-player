import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Match réservé : un rappel s'affiche en haut à droite quelques minutes
/// avant le début, avec la chaîne prête à lancer.
class MatchReminder {
  final String home;
  final String away;
  final String league;
  final String homeBadge;
  final String awayBadge;
  final DateTime start;
  final DateTime end;

  /// Chaînes qui le diffusent : (identifiant, nom, logo).
  final List<(String, String, String)> channels;

  const MatchReminder({
    required this.home,
    required this.away,
    required this.league,
    required this.homeBadge,
    required this.awayBadge,
    required this.start,
    required this.end,
    required this.channels,
  });

  String get key => '$home|$away|${start.toUtc().toIso8601String()}';
  String get title => away.isEmpty ? home : '$home – $away';

  Map<String, dynamic> toJson() => {
        'home': home,
        'away': away,
        'league': league,
        'homeBadge': homeBadge,
        'awayBadge': awayBadge,
        'time': start.toUtc().toIso8601String(),
        'end': end.toUtc().toIso8601String(),
        'channels': [
          for (final c in channels) {'id': c.$1, 'name': c.$2, 'logo': c.$3},
        ],
      };

  /// Depuis les données d'un match (télécommande ou page Matchs).
  static MatchReminder? fromJson(Map<String, dynamic> m) {
    final start = DateTime.tryParse('${m['time']}')?.toLocal();
    if (start == null) return null;
    final end = DateTime.tryParse('${m['end']}')?.toLocal() ?? start.add(const Duration(hours: 2));
    return MatchReminder(
      home: '${m['home'] ?? ''}',
      away: '${m['away'] ?? ''}',
      league: '${m['league'] ?? ''}',
      homeBadge: '${m['homeBadge'] ?? ''}',
      awayBadge: '${m['awayBadge'] ?? ''}',
      start: start,
      end: end,
      channels: [
        for (final c in (m['channels'] as List? ?? const []))
          if (c is Map) ('${c['id']}', '${c['name']}', '${c['logo'] ?? ''}'),
      ],
    );
  }
}

class MatchReminders {
  MatchReminders._();

  static const _k = 'match_reminders_v1';

  /// Avant le début, le rappel apparaît…
  static const before = Duration(minutes: 10);

  /// …et reste jusqu'à un quart d'heure après le coup d'envoi.
  static const after = Duration(minutes: 15);

  static final ValueNotifier<List<MatchReminder>> booked = ValueNotifier(const []);

  /// Rappel affiché en ce moment (null = aucun).
  static final ValueNotifier<MatchReminder?> due = ValueNotifier(null);

  /// Lance la chaîne du match (branché par la télécommande / la TV).
  static Future<void> Function(String streamId)? player;

  static final Set<String> _dismissed = {};
  static Timer? _timer;

  static Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = json.decode(p.getString(_k) ?? '[]') as List;
      booked.value = [
        for (final m in list)
          if (m is Map) MatchReminder.fromJson(Map<String, dynamic>.from(m)),
      ].whereType<MatchReminder>().where((r) => r.end.isAfter(DateTime.now())).toList();
    } catch (_) {}
    _timer ??= Timer.periodic(const Duration(seconds: 5), (_) => _tick());
    _tick();
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, json.encode([for (final r in booked.value) r.toJson()]));
  }

  static void _tick() {
    final now = DateTime.now();
    MatchReminder? show;
    for (final r in booked.value) {
      if (_dismissed.contains(r.key)) continue;
      if (now.isAfter(r.start.subtract(before)) && now.isBefore(r.start.add(after))) {
        show = r;
        break;
      }
    }
    if (due.value?.key != show?.key) due.value = show;
    // Les matchs terminés sont oubliés.
    final keep = booked.value.where((r) => r.end.isAfter(now)).toList();
    if (keep.length != booked.value.length) {
      booked.value = keep;
      _save();
    }
  }

  static bool isBooked(String key) => booked.value.any((r) => r.key == key);

  /// Match réservé qui empêche celui-ci (les deux se chevauchent).
  static MatchReminder? conflictWith(MatchReminder r) {
    for (final b in booked.value) {
      if (b.key == r.key) continue;
      if (r.start.isBefore(b.end) && b.start.isBefore(r.end)) return b;
    }
    return null;
  }

  /// Réserve le match ; renvoie un message pour l'utilisateur.
  static Future<String> book(MatchReminder r) async {
    if (isBooked(r.key)) return 'Déjà réservé : ${r.title}.';
    if (!r.end.isAfter(DateTime.now())) return 'Ce match est terminé.';
    final c = conflictWith(r);
    if (c != null) {
      return 'Impossible : « ${c.title} » est déjà réservé de ${_hm(c.start)} à ${_hm(c.end)}. '
          'Tu peux réserver un match qui commence après ${_hm(c.end)}.';
    }
    booked.value = [...booked.value, r]..sort((a, b) => a.start.compareTo(b.start));
    await _save();
    _tick();
    return 'Réservé : ${r.title} à ${_hm(r.start)}. Un rappel s\'affichera ${before.inMinutes} min avant.';
  }

  static Future<void> cancel(String key) async {
    booked.value = booked.value.where((r) => r.key != key).toList();
    await _save();
    _tick();
  }

  /// Masque le rappel en cours.
  static void dismiss() {
    final d = due.value;
    if (d != null) _dismissed.add(d.key);
    _tick();
  }

  /// Lance la première chaîne du match et ferme le rappel.
  static Future<void> watch([MatchReminder? r]) async {
    r ??= due.value;
    if (r == null) return;
    _dismissed.add(r.key);
    _tick();
    if (r.channels.isNotEmpty) await player?.call(r.channels.first.$1);
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  static String hm(DateTime d) => _hm(d);
}
