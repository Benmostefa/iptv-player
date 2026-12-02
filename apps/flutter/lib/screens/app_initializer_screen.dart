import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/screens/m3u/m3u_home_screen.dart';
import 'package:another_iptv_player/screens/playlist_screen.dart';
import 'package:another_iptv_player/screens/welcome_screen.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../repositories/user_preferences.dart';
import '../../services/app_state.dart';
import '../../services/playlist_service.dart';
import 'xtream-codes/xtream_code_home_screen.dart';

class AppInitializerScreen extends StatefulWidget {
  const AppInitializerScreen({super.key});

  @override
  State<AppInitializerScreen> createState() => _AppInitializerScreenState();
}

class _AppInitializerScreenState extends State<AppInitializerScreen> {
  bool _isLoading = true;
  Playlist? _lastPlaylist;
  bool _showWelcome = false;

  @override
  void initState() {
    super.initState();
    _loadLastPlaylist();
  }

  Future<void> _loadLastPlaylist() async {
    final lastPlaylistId = await UserPreferences.getLastPlaylist();

    if (lastPlaylistId != null) {
      final playlist = await PlaylistService.getPlaylistById(lastPlaylistId);
      if (playlist != null) {
        AppState.currentPlaylist = playlist;
        _lastPlaylist = playlist;
      }
    }

    if (_lastPlaylist == null) {
      // Premier lancement (aucun abonnement) : fenêtre d'accueil.
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool(WelcomeScreen.seenKey) ?? false;
      final none = (await PlaylistService.getPlaylists()).isEmpty;
      _showWelcome = none && !seen;
    }

    setState(() {
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_lastPlaylist == null) {
      return _showWelcome ? const WelcomeScreen() : const PlaylistScreen();
    } else {
      switch (_lastPlaylist!.type) {
        case PlaylistType.xtream:
          return XtreamCodeHomeScreen(playlist: _lastPlaylist!);
        case PlaylistType.m3u:
          return M3UHomeScreen(playlist: _lastPlaylist!);
      }
    }
  }
}
