import 'package:another_iptv_player/controllers/playlist_controller.dart';
import 'package:another_iptv_player/models/api_configuration_model.dart';
import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/repositories/iptv_repository.dart';
import 'package:another_iptv_player/screens/playlist_screen.dart';
import 'package:another_iptv_player/screens/xtream-codes/xtream_code_data_loader_screen.dart';
import 'package:another_iptv_player/services/provider_directory.dart';
import 'package:another_iptv_player/utils/app_brand.dart';
import 'package:another_iptv_player/widgets/subscription_account_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fenêtre d'accueil (premier lancement) : présentation de l'appli,
/// puis saisie du compte et de l'abonnement.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  static const seenKey = 'welcome_seen_v1';

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _page = 0;

  static const _intro = <(IconData, Color, String, String)>[
    (
      Icons.live_tv,
      Color(0xFFE50914),
      'Bienvenue sur ${AppBrand.fullName}',
      'Tes films, séries et chaînes TV, présentés comme sur Netflix : une seule affiche par film, '
          'le choix de la qualité (4K, HD…) et toutes les infos.',
    ),
    (
      Icons.collections_bookmark,
      Color(0xFFB8860B),
      'Sagas, Oscars, personnages',
      'Marvel, Star Wars, Harry Potter, James Bond… Les Oscars, la Palme d\'or, les Emmy. '
          'Batman, Spider-Man, Joker… Tout est rangé et relié à ton abonnement.',
    ),
    (
      Icons.play_circle_fill,
      Color(0xFF1E88E5),
      'Reprends où tu t\'es arrêté',
      '« Continuer la lecture », favoris « Seul » ou « En famille », mode enfants, '
          'nouveaux épisodes de tes séries, et synchronisation PC ↔ téléphone avec Trakt.',
    ),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() => _pages.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final total = _intro.length + 1;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B10),
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: _page < _intro.length
                  ? TextButton(
                      onPressed: () => _pages.animateToPage(
                        _intro.length,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOut,
                      ),
                      child: const Text('Passer'),
                    )
                  : const SizedBox(height: 48),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final p in _intro) _IntroPage(icon: p.$1, color: p.$2, title: p.$3, text: p.$4),
                  const _AccountPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  for (var i = 0; i < total; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? const Color(0xFFE50914) : Colors.white24,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const Spacer(),
                  if (_page < _intro.length)
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE50914)),
                      onPressed: _next,
                      child: Text(_page == _intro.length - 1 ? 'Commencer' : 'Suivant'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  const _IntroPage({required this.icon, required this.color, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [color, Color.lerp(color, Colors.black, 0.6)!]),
                  boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 40)],
                ),
                child: Icon(icon, size: 60, color: Colors.white),
              ),
              const SizedBox(height: 32),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 16),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dernière page : nom du compte, fournisseur, identifiants.
class _AccountPage extends StatefulWidget {
  const _AccountPage();

  @override
  State<_AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountPage> {
  final _name = TextEditingController();
  final _providerName = TextEditingController();
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _link = TextEditingController();
  List<KnownProvider> _known = const [];
  KnownProvider? _selected; // null = nouveau fournisseur
  bool _busy = false;
  bool _hidePass = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    ProviderDirectory.all().then((l) {
      if (!mounted) return;
      setState(() {
        _known = l;
        _selected = l.isNotEmpty ? l.first : null;
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _providerName, _url, _user, _pass, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pasteLink(String text) {
    final p = parseProviderLink(text);
    setState(() {
      if (p.username != null) _user.text = p.username!;
      if (p.password != null) _pass.text = p.password!;
      if (p.url != null) {
        final same = _known.where((k) => ProviderDirectory.cleanUrl(k.url) == ProviderDirectory.cleanUrl(p.url!));
        if (same.isNotEmpty) {
          _selected = same.first;
        } else {
          _selected = null;
          _url.text = p.url!;
          if (_providerName.text.isEmpty) _providerName.text = ProviderDirectory.guessName(p.url!);
        }
      }
    });
  }

  Future<void> _connect() async {
    final url = _selected?.url ?? _url.text.trim();
    final user = _user.text.trim();
    final pass = _pass.text.trim();
    final account = _name.text.trim().isEmpty ? 'Mon compte' : _name.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      setState(() => _error = 'Le lien du fournisseur doit commencer par http:// (ex. http://exemple.com:8080).');
      return;
    }
    if (user.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Entre ton identifiant et ton mot de passe (ou colle le lien complet).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = IptvRepository(ApiConfig(baseUrl: url, username: user, password: pass), account);
    final info = await repo.getPlayerInfo(forceRefresh: true);
    if (!mounted) return;
    if (info == null) {
      setState(() {
        _busy = false;
        _error = 'Connexion refusée : vérifie le fournisseur, l\'identifiant et le mot de passe.';
      });
      return;
    }
    // Le fournisseur est mémorisé : la prochaine fois, il suffit de le choisir.
    await ProviderDirectory.remember(_selected?.name ?? _providerName.text, url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WelcomeScreen.seenKey, true);
    if (!mounted) return;
    final controller = Provider.of<PlaylistController>(context, listen: false);
    final playlist = await controller.createPlaylist(
      name: account,
      type: PlaylistType.xtream,
      url: url,
      username: user,
      password: pass,
    );
    if (!mounted) return;
    if (playlist == null) {
      setState(() {
        _busy = false;
        _error = controller.error ?? 'Impossible d\'enregistrer le compte.';
      });
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => XtreamCodeDataLoaderScreen(playlist: playlist)),
    );
  }

  InputDecoration _deco(String label, IconData icon, {String? hint, Widget? suffix}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
      );

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(brightness: Brightness.dark, useMaterial3: true, colorSchemeSeed: const Color(0xFFE50914)),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Ton abonnement',
                  style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                const Text(
                  'À faire une seule fois : l\'appli se souvient de tout.',
                  style: TextStyle(color: Colors.white60),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: _deco('Nom du compte', Icons.person, hint: 'Ex. Salon, Papa, Kdmax3…'),
                ),
                const SizedBox(height: 16),
                const Text('Fournisseur', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in _known)
                      ChoiceChip(
                        avatar: const Icon(Icons.dns, size: 18),
                        label: Text(k.name),
                        selected: _selected == k,
                        onSelected: (_) => setState(() => _selected = k),
                      ),
                    ChoiceChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: const Text('Nouveau fournisseur'),
                      selected: _selected == null,
                      onSelected: (_) => setState(() => _selected = null),
                    ),
                  ],
                ),
                if (_selected == null) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _providerName,
                    decoration: _deco('Nom du fournisseur', Icons.label, hint: 'Ex. kdmax'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    onChanged: (v) {
                      if (_providerName.text.isEmpty || _providerName.text == ProviderDirectory.guessName(_url.text)) {
                        _providerName.text = ProviderDirectory.guessName(v);
                      }
                    },
                    decoration: _deco('Lien du fournisseur', Icons.link, hint: 'http://exemple.com:8080'),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_selected!.url, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _user,
                  decoration: _deco('Identifiant', Icons.account_circle),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: _hidePass,
                  decoration: _deco(
                    'Mot de passe (code de l\'abonnement)',
                    Icons.key,
                    suffix: IconButton(
                      icon: Icon(_hidePass ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _hidePass = !_hidePass),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Ou colle le lien complet reçu de ton fournisseur'),
                  children: [
                    TextField(
                      controller: _link,
                      onChanged: _pasteLink,
                      decoration: _deco('Lien complet', Icons.content_paste, hint: 'http://…?username=…&password=…'),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE50914),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _busy ? null : _connect,
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.login),
                  label: const Text('Se connecter'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool(WelcomeScreen.seenKey, true);
                          if (!context.mounted) return;
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => const PlaylistScreen()),
                          );
                        },
                  child: const Text('Autre type d\'abonnement (liste M3U…)'),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
