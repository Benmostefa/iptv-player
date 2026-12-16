import 'package:another_iptv_player/widgets/tv_tap.dart';
import 'package:another_iptv_player/services/profile_service.dart';
import 'package:flutter/material.dart';

/// Image de profil : un animal sur un dégradé, coins arrondis.
class ProfileAvatarView extends StatelessWidget {
  final int avatar;
  final double size;
  final bool selected;

  /// Rond (barre du haut) au lieu d'un carré arrondi.
  final bool round;
  const ProfileAvatarView({super.key, required this.avatar, this.size = 120, this.selected = false, this.round = false});

  @override
  Widget build(BuildContext context) {
    final (emoji, c1, c2) = ProfileAvatars.of(avatar);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(round ? size / 2 : size * 0.12),
        gradient: LinearGradient(colors: [c1, c2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: selected ? Colors.white : Colors.transparent, width: size > 60 ? 3 : 2),
      ),
      alignment: Alignment.center,
      child: Text(emoji, style: TextStyle(fontSize: size * 0.55)),
    );
  }
}

/// Écran « Qui regarde ? » (au lancement s'il y a plusieurs profils, ou en
/// touchant l'image de profil en haut à droite).
class WhoIsWatchingScreen extends StatefulWidget {
  /// Au lancement : pas de bouton retour, il faut choisir.
  final bool atStartup;
  const WhoIsWatchingScreen({super.key, this.atStartup = false});

  @override
  State<WhoIsWatchingScreen> createState() => _WhoIsWatchingScreenState();
}

class _WhoIsWatchingScreenState extends State<WhoIsWatchingScreen> {
  bool _manage = false;

  Future<void> _choose(Profile p) async {
    if (_manage) {
      await _edit(p);
      return;
    }
    await ProfileService.select(p);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _edit(Profile? p) async {
    await showDialog<void>(context: context, builder: (_) => ProfileEditDialog(profile: p));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ProfileService.profiles;
    final w = MediaQuery.sizeOf(context).width;
    final tile = (w < 600 ? 96.0 : 140.0);
    return PopScope(
      canPop: !widget.atStartup,
      child: Scaffold(
        backgroundColor: const Color(0xFF141414),
        appBar: widget.atStartup
            ? null
            : AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white, elevation: 0),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _manage ? 'Gérer les profils' : 'Qui regarde ?',
                    style: TextStyle(color: Colors.white, fontSize: w < 600 ? 28 : 44, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 32),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: w < 600 ? 18 : 32,
                    runSpacing: 24,
                    children: [
                      for (final p in profiles)
                        _ProfileTile(
                          profile: p,
                          size: tile,
                          manage: _manage,
                          autofocus: p == profiles.first,
                          onTap: () => _choose(p),
                        ),
                      if (profiles.length < 6) _AddTile(size: tile, onTap: () => _edit(null)),
                    ],
                  ),
                  const SizedBox(height: 40),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _manage ? Colors.black : Colors.white70,
                      backgroundColor: _manage ? Colors.white : Colors.transparent,
                      side: const BorderSide(color: Colors.white54),
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                      shape: const RoundedRectangleBorder(),
                    ),
                    onPressed: () => setState(() => _manage = !_manage),
                    child: Text(_manage ? 'Terminé' : 'GÉRER LES PROFILS', style: const TextStyle(letterSpacing: 1.5)),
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

class _ProfileTile extends StatefulWidget {
  final Profile profile;
  final double size;
  final bool manage;
  final VoidCallback onTap;
  final bool autofocus;
  const _ProfileTile({
    required this.profile,
    required this.size,
    required this.manage,
    required this.onTap,
    this.autofocus = false,
  });

  @override
  State<_ProfileTile> createState() => _ProfileTileState();
}

class _ProfileTileState extends State<_ProfileTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: TvTap(
        onTap: widget.onTap,
        autofocus: widget.autofocus,
        onFocusChange: (f) => setState(() => _hover = f),
        child: Builder(
          builder: (_) => SizedBox(
            width: widget.size,
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    ProfileAvatarView(avatar: p.avatar, size: widget.size, selected: _hover),
                    if (widget.manage)
                      Container(
                        width: widget.size,
                        height: widget.size,
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(widget.size * 0.12),
                        ),
                        child: Icon(Icons.edit_outlined, color: Colors.white, size: widget.size * 0.3),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _hover ? Colors.white : Colors.white60, fontSize: 16),
                ),
                if (p.kids)
                  const Text('Enfant', style: TextStyle(color: Colors.lightBlueAccent, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  final double size;
  final VoidCallback onTap;
  const _AddTile({required this.size, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return TvTap(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SizedBox(
          width: size,
          child: Column(
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(size * 0.12),
                  border: Border.all(color: Colors.white24, width: 2),
                ),
                child: Icon(Icons.add_circle, color: Colors.white54, size: size * 0.45),
              ),
              const SizedBox(height: 10),
              const Text('Ajouter un profil', style: TextStyle(color: Colors.white60, fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Créer ou modifier un profil : nom, image, profil enfant.
class ProfileEditDialog extends StatefulWidget {
  final Profile? profile;
  const ProfileEditDialog({super.key, this.profile});

  @override
  State<ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<ProfileEditDialog> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late int _avatar = widget.profile?.avatar ?? (ProfileService.profiles.length * 3) % ProfileAvatars.all.length;
  late bool _kids = widget.profile?.kids ?? false;

  Future<void> _save() async {
    final p = widget.profile;
    if (p == null) {
      await ProfileService.add(_name.text, _avatar, kids: _kids);
    } else {
      final name = _name.text.trim().isEmpty ? p.name : _name.text.trim();
      final updated = p.copyWith(name: name, avatar: _avatar, kids: _kids);
      await ProfileService.update(updated);
      if (ProfileService.active.value.id == p.id) await ProfileService.select(updated);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final p = widget.profile!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer « ${p.name} » ?'),
        content: const Text('Son historique, « Continuer la lecture » et ses favoris ne seront plus visibles.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await ProfileService.remove(p);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.profile != null;
    return AlertDialog(
      title: Text(editing ? 'Modifier le profil' : 'Nouveau profil'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProfileAvatarView(avatar: _avatar, size: 72),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _name,
                      autofocus: !editing,
                      maxLength: 20,
                      decoration: const InputDecoration(labelText: 'Nom', border: OutlineInputBorder()),
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('Choisis une image'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < ProfileAvatars.all.length; i++)
                    TvTap(
                      onTap: () => setState(() => _avatar = i),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: ProfileAvatarView(avatar: i, size: 56, selected: i == _avatar),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _kids,
                onChanged: (v) => setState(() => _kids = v),
                title: const Text('Profil enfant'),
                subtitle: const Text('Active le mode enfant quand ce profil est choisi'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (editing && !widget.profile!.isMain)
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Supprimer'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: _save, child: const Text('Enregistrer')),
      ],
    );
  }
}

/// Image du profil actif dans la barre du haut : touche pour changer.
class ProfileSwitchButton extends StatelessWidget {
  const ProfileSwitchButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Profile>(
      valueListenable: ProfileService.active,
      builder: (context, p, _) => Tooltip(
        message: 'Profil : ${p.name} (changer)',
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const WhoIsWatchingScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: ProfileAvatarView(avatar: p.avatar, size: 34),
          ),
        ),
      ),
    );
  }
}
