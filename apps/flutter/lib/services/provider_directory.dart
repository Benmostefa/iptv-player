import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Fournisseur IPTV mémorisé : un nom (ex. « kdmax ») et l'adresse du serveur.
class KnownProvider {
  final String name;
  final String url;
  const KnownProvider(this.name, this.url);

  Map<String, String> toJson() => {'name': name, 'url': url};
}

/// Liste des fournisseurs déjà utilisés sur cet appareil : la prochaine fois,
/// on choisit « kdmax » au lieu de retaper le lien http.
class ProviderDirectory {
  ProviderDirectory._();

  static const prefKey = 'known_providers_v1';

  static String cleanUrl(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  /// Nom proposé à partir de l'adresse (ex. http://kdmax.tv:8080 → kdmax).
  static String guessName(String url) {
    final host = Uri.tryParse(url.trim())?.host ?? '';
    if (host.isEmpty) return 'Mon fournisseur';
    if (RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(host)) return host;
    final parts = host.split('.').where((p) => p != 'www' && p.length > 1).toList();
    if (parts.isEmpty) return host;
    return parts.length >= 2 ? parts[parts.length - 2] : parts.first;
  }

  static Future<List<KnownProvider>> all() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final list = json.decode(prefs.getString(prefKey) ?? '[]') as List;
      return [
        for (final m in list)
          if (m is Map && m['name'] is String && m['url'] is String)
            KnownProvider(m['name'] as String, m['url'] as String),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Ajoute ou met à jour un fournisseur (même adresse = même fournisseur).
  static Future<void> remember(String name, String url) async {
    final clean = cleanUrl(url);
    if (clean.isEmpty) return;
    final list = (await all()).where((p) => cleanUrl(p.url) != clean).toList();
    list.insert(0, KnownProvider(name.trim().isEmpty ? guessName(clean) : name.trim(), clean));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, json.encode([for (final p in list) p.toJson()]));
  }

  /// Ajoute le fournisseur seulement s'il n'est pas déjà connu.
  static Future<void> rememberIfNew(String url) async {
    final clean = cleanUrl(url);
    if (clean.isEmpty) return;
    if ((await all()).any((p) => cleanUrl(p.url) == clean)) return;
    await remember('', clean);
  }

  static Future<void> forget(KnownProvider p) async {
    final list = (await all()).where((x) => cleanUrl(x.url) != cleanUrl(p.url)).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, json.encode([for (final p in list) p.toJson()]));
  }
}
