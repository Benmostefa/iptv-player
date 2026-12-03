import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:another_iptv_player/data/discovery_catalog.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/catalog_index.dart';
import 'package:another_iptv_player/services/discovery_service.dart';
import 'package:another_iptv_player/services/provider_tmdb_index.dart';
import 'package:file_picker/file_picker.dart';

/// Rapport de reconnaissance : pour chaque film des Oscars, Palme d'or et
/// sagas, le film trouvé chez le fournisseur (et comment), ou les noms les
/// plus proches s'il n'est pas trouvé. À envoyer pour corriger les erreurs.
class MatchReport {
  MatchReport._();

  static Future<String?> build({void Function(String step)? onStep}) async {
    final playlist = AppState.currentPlaylist;
    if (playlist == null) return 'Ouvre d\'abord ton abonnement.';
    await CatalogIndex.ensureLoaded();
    await ProviderTmdbIndex.ensureLoaded(playlist.id);

    final b = StringBuffer()
      ..writeln('RAPPORT DE RECONNAISSANCE — ${DateTime.now().toIso8601String().substring(0, 16)}')
      ..writeln('Films dans l\'abonnement : ${CatalogIndex.movieCount}, séries : ${CatalogIndex.seriesCount}')
      ..writeln('Identifiants TMDB donnés par le fournisseur : '
          '${ProviderTmdbIndex.knownMovies} films, ${ProviderTmdbIndex.knownSeries} séries')
      ..writeln();

    Future<void> section(String title, Future<List<DiscoveryEntry>> f) async {
      onStep?.call(title);
      final entries = await f;
      final ok = entries.where((e) => e.available).length;
      b.writeln('=== $title : $ok / ${entries.length} trouvés ===');
      for (final e in entries) {
        final t = e.tmdb;
        final key = '${t.isTv ? 'tv' : 'movie'}:${t.id}';
        final head = '${t.title} (${t.year ?? '?'}) [tmdb ${t.id}]';
        if (e.available) {
          final how = DiscoveryService.matchReason[key] ?? 'catégorie du fournisseur';
          b.writeln('  OK  $head  →  « ${e.item!.name} »  ($how)');
        } else {
          b.writeln('  --  $head  : pas trouvé');
          DiscoveryService.matchReason.forEach((k, v) {
            if (k.startsWith('$key|refus|')) {
              b.writeln('        refusé : « ${k.substring('$key|refus|'.length)} » ($v)');
            }
          });
          final near = await CatalogIndex.nearest(
            [t.title, if (t.originalTitle != null) t.originalTitle!],
            isTv: t.isTv,
          );
          for (final n in near) {
            b.writeln('        proche : « ${n.$1} » (${n.$2.toStringAsFixed(2)})');
          }
        }
      }
      b.writeln();
    }

    for (final a in DiscoveryCatalog.movieAwards) {
      await section('${a.name} — ${a.subtitle}', DiscoveryService.award(a));
    }
    for (final s in DiscoveryCatalog.movieSagas) {
      await section('Saga ${s.name}', DiscoveryService.saga(s));
    }

    final bytes = Uint8List.fromList(utf8.encode(b.toString()));
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Enregistrer le rapport',
      fileName: 'rapport-reconnaissance.txt',
      type: FileType.custom,
      allowedExtensions: const ['txt'],
      bytes: bytes,
    );
    if (path == null) return null;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    return 'Rapport enregistré. Envoie-le dans la conversation avec Claude.';
  }
}
