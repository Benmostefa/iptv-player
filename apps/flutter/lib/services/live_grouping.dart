import 'package:another_iptv_player/models/category.dart';
import 'package:another_iptv_player/models/live_stream.dart';
import 'package:flutter/material.dart';

/// Bouquet par thème : « FR SPORTS FHD » et « FR SPORTS SD » ne font qu'un.
class LiveBouquet {
  final String id; // pays|thème
  final String name;
  final String country; // code (FR, UK, AR…) ou '' si inconnu
  final IconData icon;
  final List<String> categoryIds;
  const LiveBouquet(this.id, this.name, this.country, this.icon, this.categoryIds);
}

/// Une version d'une chaîne (qualité).
class LiveVariant {
  final String quality; // 4K, FHD, HD, SD, HEVC ou ''
  final LiveStream stream;
  const LiveVariant(this.quality, this.stream);
}

class LiveGrouping {
  LiveGrouping._();

  static final _qualityRe = RegExp(
    r'(?<![A-Za-z0-9])(4K|UHD|FHD|FULL ?HD|HD|SD|HEVC|H\.?265|1080P?|720P?|LQ|HQ|ᵁᴴᴰ|ᶠᴴᴰ|ᴴᴰ|ˢᴰ|ᴴᴱⱽᶜ|4ᴷ)(?![A-Za-z0-9])',
    caseSensitive: false,
  );

  static final _countryRe = RegExp(r'^\W*([A-Za-z]{2,3})\s*(?:[|:\-–•►▶]|\s)\s*');

  static const _countryWords = {
    'FRANCE': 'FR', 'FRENCH': 'FR', 'ARABIC': 'AR', 'ARAB': 'AR', 'ARABE': 'AR',
    'BELGIQUE': 'BE', 'BELGIUM': 'BE', 'SUISSE': 'CH', 'CANADA': 'CA', 'USA': 'US',
    'ENGLAND': 'UK', 'MAROC': 'MA', 'ALGERIE': 'DZ', 'TUNISIE': 'TN', 'AFRIQUE': 'AF', 'AFRICA': 'AF',
    'TURKEY': 'TR', 'TURQUIE': 'TR', 'ITALIA': 'IT', 'ESPANA': 'ES', 'PORTUGAL': 'PT', 'GERMANY': 'DE',
  };

  static const _known = {
    'FR', 'UK', 'GB', 'US', 'BE', 'CH', 'CA', 'DE', 'ES', 'IT', 'PT', 'TR', 'MA', 'DZ', 'TN', 'AR', 'AF',
    'NL', 'PL', 'RO', 'GR', 'RU', 'IN', 'PK', 'IR', 'KU', 'LB', 'EG', 'SA', 'AE', 'QA', 'SN', 'CI', 'CM',
    'LAT', 'BR', 'MX', 'AL', 'EX', 'SE', 'NO', 'DK', 'FI', 'AT', 'HU', 'CZ', 'RS', 'HR', 'BA', 'BG', 'UA',
  };

  /// Drapeau (emoji) et nom du pays d'un code.
  static (String, String) flagOf(String code) {
    switch (code) {
      case '':
        return ('🌐', 'Autres');
      case 'AR':
        return ('🌙', 'Arabe');
      case 'AF':
        return ('🌍', 'Afrique');
      case 'LAT':
        return ('🌎', 'Latino');
      case 'EX':
        return ('🌐', 'Ex-Yougoslavie');
      case 'KU':
        return ('🏳️', 'Kurde');
      case 'UK':
        return ('🇬🇧', 'Royaume-Uni');
    }
    if (code.length == 2) {
      final a = code.codeUnitAt(0) - 65 + 0x1F1E6;
      final b = code.codeUnitAt(1) - 65 + 0x1F1E6;
      return (String.fromCharCodes([a, b]), code);
    }
    return ('🌐', code);
  }

  static String _country(String name) {
    final up = name.toUpperCase();
    final m = _countryRe.firstMatch(up);
    if (m != null && _known.contains(m.group(1))) return m.group(1) == 'GB' ? 'UK' : m.group(1)!;
    for (final e in _countryWords.entries) {
      if (RegExp('(^|\\W)${e.key}(\\W|\$)').hasMatch(up)) return e.value;
    }
    return '';
  }

  static String qualityOf(String name) {
    final m = _qualityRe.firstMatch(name);
    if (m == null) return '';
    final q = m.group(1)!.toUpperCase().replaceAll(' ', '');
    if (q == '4K' || q == 'UHD' || q == 'ᵁᴴᴰ' || q == '4ᴷ') return '4K';
    if (q == 'FHD' || q == 'FULLHD' || q.startsWith('1080') || q == 'ᶠᴴᴰ') return 'FHD';
    if (q == 'HD' || q.startsWith('720') || q == 'ᴴᴰ' || q == 'HQ') return 'HD';
    if (q == 'SD' || q == 'LQ' || q == 'ˢᴰ') return 'SD';
    return 'HEVC';
  }

  static int qualityRank(String q) => switch (q) {
        '4K' => 5,
        'FHD' => 4,
        'HEVC' => 3,
        'HD' => 3,
        '' => 2,
        _ => 1,
      };

  /// Nom sans pays ni qualité, pour l'affichage et le regroupement.
  static String clean(String name, {bool dropCountry = true}) {
    var s = name.replaceAll(_qualityRe, ' ');
    if (dropCountry) {
      final m = _countryRe.firstMatch(s.toUpperCase());
      if (m != null && _known.contains(m.group(1))) s = s.substring(m.end);
    }
    s = s.replaceAll(RegExp(r'[|►▶•\[\]()]+'), ' ');
    s = s.replaceAll(RegExp(r'\s*[-–:]\s*$'), '');
    s = s.replaceAll(RegExp(r'^\s*[-–:]\s*'), '');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _key(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[àâä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[îï]'), 'i')
      .replaceAll(RegExp(r'[ôö]'), 'o')
      .replaceAll(RegExp(r'[ùûü]'), 'u')
      .replaceAll(RegExp(r'[^a-z0-9+]+'), '');

  /// Thème d'un bouquet : (clé, nom, icône).
  static (String, String, IconData) themeOf(String name) {
    final n = _key(name);
    bool has(List<String> words) => words.any(n.contains);
    if (has(['sport', 'bein', 'foot', 'rmc', 'eurosport', 'dazn', 'nba', 'f1', 'ligue', 'match', 'ufc', 'boxe'])) {
      return ('sport', 'Sport', Icons.sports_soccer);
    }
    if (has(['news', 'info', 'actualit'])) return ('news', 'Information', Icons.newspaper);
    if (has(['kid', 'enfant', 'jeunesse', 'cartoon', 'disney', 'junior', 'anime', 'manga'])) {
      return ('kids', 'Enfants', Icons.child_care);
    }
    if (has(['cinema', 'film', 'movie', 'canal', 'ocs', 'cine'])) return ('movies', 'Cinéma', Icons.movie);
    if (has(['serie', 'show'])) return ('series', 'Séries', Icons.tv);
    if (has(['music', 'musique', 'radio', 'mtv'])) return ('music', 'Musique', Icons.music_note);
    if (has(['doc', 'decouverte', 'nature', 'geo', 'histoire', 'animal', 'science'])) {
      return ('docs', 'Documentaires', Icons.public);
    }
    if (has(['islam', 'coran', 'quran', 'relig', 'church', 'chretien'])) return ('religion', 'Religion', Icons.mosque);
    if (has(['ppv', 'event', 'evenement'])) return ('events', 'Événements', Icons.event);
    if (has(['vod', '247'])) return ('vod', '24/7', Icons.video_library);
    if (has(['divert', 'entertain', 'variet', 'comed', 'humour', 'lifestyle', 'cuisine', 'mbc', 'rotana'])) {
      return ('fun', 'Divertissement', Icons.theater_comedy);
    }
    return ('general', 'Généralistes', Icons.live_tv);
  }

  static IconData iconOf(String name) => themeOf(name).$3;

  /// Regroupe les catégories du fournisseur par pays + thème.
  static List<LiveBouquet> bouquets(List<Category> cats) {
    final byKey = <String, List<Category>>{};
    final names = <String, String>{};
    final countries = <String, String>{};
    for (final c in cats) {
      final country = _country(c.categoryName);
      final theme = clean(c.categoryName);
      final k = '$country|${_key(theme.isEmpty ? c.categoryName : theme)}';
      byKey.putIfAbsent(k, () => []).add(c);
      names.putIfAbsent(k, () => theme.isEmpty ? c.categoryName : theme);
      countries[k] = country;
    }
    return [
      for (final e in byKey.entries)
        LiveBouquet(
          e.key,
          names[e.key]!,
          countries[e.key]!,
          iconOf(names[e.key]!),
          [for (final c in e.value) c.categoryId],
        ),
    ];
  }

  /// Regroupe les chaînes par nom (sans qualité). Renvoie, dans l'ordre du
  /// fournisseur, une chaîne « représentante » et toutes ses versions.
  static List<(LiveStream, List<LiveVariant>)> channels(List<LiveStream> all) {
    final order = <String>[];
    final groups = <String, List<LiveVariant>>{};
    for (final l in all) {
      final k = _key(clean(l.name));
      final key = k.isEmpty ? l.streamId : k;
      if (!groups.containsKey(key)) order.add(key);
      final list = groups.putIfAbsent(key, () => []);
      if (!list.any((v) => v.stream.streamId == l.streamId)) list.add(LiveVariant(qualityOf(l.name), l));
    }
    return [
      for (final k in order)
        () {
          final v = groups[k]!..sort((a, b) => qualityRank(b.quality).compareTo(qualityRank(a.quality)));
          return (v.first.stream, v);
        }(),
    ];
  }
}
