import 'dart:convert';

import 'package:another_iptv_player/services/kids_mode.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un profil « Qui regarde ? » : son propre historique, « Continuer la
/// lecture » et ses favoris, sur le même abonnement.
class Profile {
  final String id;
  final String name;
  final int avatar;
  final bool kids;
  const Profile({required this.id, required this.name, required this.avatar, this.kids = false});

  bool get isMain => id == ProfileService.mainId;

  Profile copyWith({String? name, int? avatar, bool? kids}) =>
      Profile(id: id, name: name ?? this.name, avatar: avatar ?? this.avatar, kids: kids ?? this.kids);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'avatar': avatar, 'kids': kids};

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: '${j['id']}',
        name: '${j['name'] ?? 'Profil'}',
        avatar: (j['avatar'] as num?)?.toInt() ?? 0,
        kids: j['kids'] == true,
      );
}

/// Images de profil (créations originales : un animal sur un dégradé).
class ProfileAvatars {
  ProfileAvatars._();

  static const List<(String, Color, Color)> all = [
    ('🦊', Color(0xFFFF7A18), Color(0xFFAF002D)),
    ('🐼', Color(0xFF3A7BD5), Color(0xFF00D2FF)),
    ('🐯', Color(0xFFF7971E), Color(0xFFFFD200)),
    ('🦁', Color(0xFFDA4453), Color(0xFF89216B)),
    ('🐸', Color(0xFF11998E), Color(0xFF38EF7D)),
    ('🐙', Color(0xFF8E2DE2), Color(0xFF4A00E0)),
    ('🐧', Color(0xFF2C3E50), Color(0xFF4CA1AF)),
    ('🦄', Color(0xFFEC77AB), Color(0xFF7873F5)),
    ('🐵', Color(0xFF834D9B), Color(0xFFD04ED6)),
    ('🐨', Color(0xFF606C88), Color(0xFF3F4C6B)),
    ('🤖', Color(0xFF0F2027), Color(0xFF2C5364)),
    ('👾', Color(0xFF6A3093), Color(0xFFA044FF)),
    ('🐶', Color(0xFFE65C00), Color(0xFFF9D423)),
    ('🐱', Color(0xFFEE0979), Color(0xFFFF6A00)),
    ('🐻', Color(0xFF603813), Color(0xFFB29F94)),
    ('🦉', Color(0xFF134E5E), Color(0xFF71B280)),
    ('🐢', Color(0xFF00B09B), Color(0xFF96C93D)),
    ('🦖', Color(0xFF1D976C), Color(0xFF93F9B9)),
    ('🚀', Color(0xFF141E30), Color(0xFF243B55)),
    ('⚽', Color(0xFF0B486B), Color(0xFFF56217)),
    // Héros, magie, monstres, espace, animaux de dessins animés…
    ('🦸', Color(0xFFC31432), Color(0xFF240B36)),
    ('🦹', Color(0xFF232526), Color(0xFF414345)),
    ('🕷️', Color(0xFFB20A2C), Color(0xFF1A2980)),
    ('🦇', Color(0xFF000000), Color(0xFF434343)),
    ('🧙', Color(0xFF4B134F), Color(0xFFC94B4B)),
    ('🧝', Color(0xFF0F9B0F), Color(0xFF000000)),
    ('🧛', Color(0xFF870000), Color(0xFF190A05)),
    ('🧟', Color(0xFF56AB2F), Color(0xFF2C3E50)),
    ('👻', Color(0xFF757F9A), Color(0xFFD7DDE8)),
    ('🎃', Color(0xFFFF8008), Color(0xFF3A1C71)),
    ('🥷', Color(0xFF141E30), Color(0xFF434343)),
    ('🤠', Color(0xFFB79891), Color(0xFF94716B)),
    ('🕵️', Color(0xFF283048), Color(0xFF859398)),
    ('👸', Color(0xFFF953C6), Color(0xFFB91D73)),
    ('🤴', Color(0xFFF09819), Color(0xFFEDDE5D)),
    ('🧞', Color(0xFF00C6FF), Color(0xFF0072FF)),
    ('🧜', Color(0xFF1CB5E0), Color(0xFF000851)),
    ('🧚', Color(0xFFFC5C7D), Color(0xFF6A82FB)),
    ('👽', Color(0xFF56AB2F), Color(0xFFA8E063)),
    ('🛸', Color(0xFF0F0C29), Color(0xFF302B63)),
    ('🪐', Color(0xFF2B5876), Color(0xFF4E4376)),
    ('⚔️', Color(0xFF3E5151), Color(0xFFDECBA4)),
    ('🛡️', Color(0xFF4568DC), Color(0xFFB06AB3)),
    ('🏴‍☠️', Color(0xFF000000), Color(0xFF3A3A3A)),
    ('🐉', Color(0xFFED213A), Color(0xFF93291E)),
    ('🦈', Color(0xFF2193B0), Color(0xFF6DD5ED)),
    ('🐺', Color(0xFF485563), Color(0xFF29323C)),
    ('🦅', Color(0xFF8E0E00), Color(0xFF1F1C18)),
    ('🐭', Color(0xFFBDC3C7), Color(0xFF2C3E50)),
    ('🐰', Color(0xFFFFAFBD), Color(0xFFFFC3A0)),
    ('🦝', Color(0xFF5C258D), Color(0xFF4389A2)),
    ('🐹', Color(0xFFF2994A), Color(0xFFF2C94C)),
    ('🦒', Color(0xFFF7B733), Color(0xFFFC4A1A)),
    ('🐘', Color(0xFF8E9EAB), Color(0xFFEEF2F3)),
    ('🦋', Color(0xFF7F00FF), Color(0xFFE100FF)),
    ('🐝', Color(0xFFF7971E), Color(0xFF000000)),
    ('🎬', Color(0xFF232526), Color(0xFFE52D27)),
    ('🍿', Color(0xFFE52D27), Color(0xFFF1C40F)),
    ('🎮', Color(0xFF6441A5), Color(0xFF2A0845)),
    ('🏀', Color(0xFFF46B45), Color(0xFFEEA849)),
    ('🏎️', Color(0xFFCB2D3E), Color(0xFFEF473A)),
    ('🎸', Color(0xFF000000), Color(0xFFE74C3C)),
    ('👑', Color(0xFFF7971E), Color(0xFFFFD200)),
    ('⭐', Color(0xFF1D2B64), Color(0xFFF8CDDA)),
  ];

  static (String, Color, Color) of(int i) => all[i.abs() % all.length];
}

class ProfileService {
  ProfileService._();

  static const mainId = 'main';
  static const _kProfiles = 'profiles_v1';
  static const _kActive = 'profile_active_v1';

  static final ValueNotifier<Profile> active =
      ValueNotifier(const Profile(id: mainId, name: 'Moi', avatar: 0));
  static List<Profile> _profiles = const [Profile(id: mainId, name: 'Moi', avatar: 0)];
  static bool _loaded = false;

  /// Le choix « Qui regarde ? » a été fait depuis le lancement.
  static bool pickedThisLaunch = false;

  static List<Profile> get profiles => List.unmodifiable(_profiles);
  static bool get hasSeveral => _profiles.length > 1;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kProfiles);
      if (raw != null) {
        final list = [
          for (final e in json.decode(raw) as List)
            if (e is Map) Profile.fromJson(Map<String, dynamic>.from(e)),
        ];
        if (list.isNotEmpty) {
          if (!list.any((x) => x.isMain)) list.insert(0, const Profile(id: mainId, name: 'Moi', avatar: 0));
          _profiles = list;
        }
      }
      final activeId = p.getString(_kActive) ?? mainId;
      active.value = _profiles.firstWhere((x) => x.id == activeId, orElse: () => _profiles.first);
    } catch (e) {
      debugPrint('Profiles load: $e');
    }
  }

  static Future<void> reload() async {
    _loaded = false;
    await load();
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kProfiles, json.encode([for (final x in _profiles) x.toJson()]));
    await p.setString(_kActive, active.value.id);
  }

  static Future<void> select(Profile profile) async {
    pickedThisLaunch = true;
    active.value = profile;
    // Profil enfant : le mode enfant suit le profil.
    if (KidsMode.enabled.value != profile.kids) await KidsMode.toggle();
    await _save();
  }

  static Future<Profile> add(String name, int avatar, {bool kids = false}) async {
    final p = Profile(
      id: 'p${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Profil ${_profiles.length + 1}' : name.trim(),
      avatar: avatar,
      kids: kids,
    );
    _profiles = [..._profiles, p];
    await _save();
    return p;
  }

  static Future<void> update(Profile profile) async {
    _profiles = [for (final x in _profiles) x.id == profile.id ? profile : x];
    if (active.value.id == profile.id) active.value = profile;
    await _save();
  }

  /// Supprime le profil (son historique et ses favoris restent en base,
  /// mais ne sont plus visibles).
  static Future<void> remove(Profile profile) async {
    if (profile.isMain) return;
    _profiles = _profiles.where((x) => x.id != profile.id).toList();
    if (active.value.id == profile.id) active.value = _profiles.first;
    await _save();
  }

  // ---- Séparation des données ----------------------------------------------
  // Le profil principal garde les données existantes telles quelles ; les
  // autres profils enregistrent sous "abonnement~profil".

  static String scope(String playlistId) {
    final base = baseOf(playlistId);
    final id = active.value.id;
    return id == mainId ? base : '$base~$id';
  }

  static String baseOf(String stored) {
    final i = stored.indexOf('~');
    return i < 0 ? stored : stored.substring(0, i);
  }

  static bool isActive(String stored) {
    final i = stored.indexOf('~');
    final owner = i < 0 ? mainId : stored.substring(i + 1);
    return owner == active.value.id;
  }
}
