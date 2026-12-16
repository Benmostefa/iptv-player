import 'package:another_iptv_player/services/match_reminders.dart';
import 'package:another_iptv_player/widgets/reminder_banner.dart';
import 'package:another_iptv_player/services/sync_service.dart';
import 'package:flutter/services.dart';
import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:another_iptv_player/services/weather_service.dart';
import 'package:another_iptv_player/services/remote_control.dart';
import 'package:another_iptv_player/widgets/tv_focus_ring.dart';
import 'package:another_iptv_player/services/profile_service.dart';
import 'package:another_iptv_player/utils/rating_utils.dart';
import 'package:another_iptv_player/services/favorite_lists.dart';
import 'package:another_iptv_player/services/update_service.dart';
import 'package:another_iptv_player/services/kids_mode.dart';
import 'package:another_iptv_player/controllers/playlist_controller.dart';
import 'package:another_iptv_player/screens/app_initializer_screen.dart';
import 'package:flutter/material.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'controllers/locale_provider.dart';
import 'controllers/theme_provider.dart';
import 'l10n/app_localizations.dart';
import 'l10n/supported_languages.dart';
import 'utils/app_themes.dart';
import 'utils/mouse_navigation.dart';

Future<void> main() async {
  await setupServiceLocator();
  await KidsMode.load();
  // Erreur d'affichage : un message lisible au lieu d'un écran vide.
  ErrorWidget.builder = (details) => Container(
        color: const Color(0xFF1A1A1A),
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        child: Text(
          'Erreur d\'affichage : ${details.exceptionAsString()}',
          style: const TextStyle(color: Colors.orangeAccent, fontSize: 13),
          textDirection: TextDirection.ltr,
        ),
      );
  await ProfileService.load();
  await TvMode.load();
  await WeatherService.load();
  await SyncService.init();
  MatchReminders.player = RemoteControlServer.playLive;
  MatchReminders.init();
  RemoteControlServer.startIfEnabled();
  await FavoriteLists.load();
  await loadTmdbRatings();
  UpdateService.cleanupOldFiles();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => PlaylistController()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final localeProvider = Provider.of<LocaleProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      locale: localeProvider.locale,
      supportedLocales:
      supportedLanguages.map((lang) => Locale(lang['code'])).toList(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      title: 'Another IPTV Player',
      theme: AppThemes.lightTheme,
      darkTheme: AppThemes.darkTheme,
      themeMode: themeProvider.themeMode,
      navigatorKey: appNavigatorKey,
      navigatorObservers: [MouseNavigationObserver.instance, RemoteRoutes.instance],
      // Boutons Retour / Avancer de la souris.
      // Télécommande : OK / Entrée / bouton A valident l'élément choisi.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
      },
      builder: (context, child) => TvFocusRing(
        child: MouseNavigationListener(
          child: Stack(
            fit: StackFit.expand,
            children: [
              child ?? const SizedBox.shrink(),
              // Rappel de match réservé (en haut à droite, partout dans l'appli).
              const ReminderBanner(),
            ],
          ),
        ),
      ),
      home: AppInitializerScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
